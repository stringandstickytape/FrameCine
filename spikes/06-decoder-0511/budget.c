// Spike 06: how many CAPTURE buffers does the decoder take for a stream, and how fast does it then decode?
// A decode-only V4L2 client (no GPU). It feeds a raw Annex-B HEVC file, sets CAPTURE up at the source change with
// --initial buffers, adds --add more one at a time with VIDIOC_CREATE_BUFS (before or after STREAMON), then decodes
// the file --loops times while it keeps --hold decoded pictures out of the driver, as a player's queue does.
//
//   aarch64-linux-gnu-gcc -O2 -Wall -Wextra -std=gnu11 -o budget budget.c
//   ./budget --file clip.hevc --size 7680x3840 --capture P010 [--declare 4096x2320] [--initial N] [--add N]
//            [--add-early] [--hold N] [--loops N] [--device /dev/video-dec0]
// One "RESULT" line at the end. Exit 0 when every picture came out.
//
// Spike 07 (AV1) added: --av1 (the file is IVF, a temporal unit per buffer), --strip-td, --seq-first, --wait-change,
// --settle-ms N, --pace FPS, --refeed (after a picture the decoder failed on, the units go in again from the keyframe),
// --trace N (the first N CAPTURE buffers as they come out), and a "FAILED" line after "RESULT".

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#include <linux/videodev2.h>

#define OUT_TYPE V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE
#define CAP_TYPE V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE
#define N_OUT 8
#define MAX_CAP 64

static struct {
	const char *file, *device;
	uint32_t width, height, declare_w, declare_h, capture;
	int initial; // -1: the driver's minimum + 2. 0: the driver's minimum.
	int add, hold, loops;
	bool add_early;
} o = { .device = "/dev/video-dec0", .initial = -1, .loops = 1 };

struct au {
	size_t off, len;
};
static uint8_t *data;
static size_t data_size;
static struct au *aus;
static size_t n_aus, max_au;
static bool wait_change; // --wait-change: one unit goes in; the next ones after CAPTURE is set up.
static bool seq_first; // --seq-first (AV1): the sequence header alone goes in first; the units after CAPTURE is set up.
static struct au seq_header;
static bool refeed; // --refeed: a failed picture (ERROR with a frame type) sends the feeding back to the pass's keyframe.
static int settle_ms; // --settle-ms N: a wait after CAPTURE is set up, before more goes in.

static double now_s(void) {
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
}

static const char *fourcc_str(uint32_t f) {
	static char s[4][5];
	static int i;
	char *r = s[i++ & 3];
	r[0] = (char)(f & 0xff), r[1] = (char)((f >> 8) & 0xff), r[2] = (char)((f >> 16) & 0xff), r[3] = (char)((f >> 24) & 0xff), r[4] = 0;
	return r;
}

static int xioctl(int fd, unsigned long req, void *arg, const char *name) {
	int r;
	do {
		r = ioctl(fd, req, arg);
	} while (r < 0 && errno == EINTR);
	if (r < 0 && name) {
		const int e = errno;
		printf("  %s: %s\n", name, strerror(e));
		errno = e;
	}
	return r;
}

// Access units of an Annex-B HEVC stream: one starts at the first slice segment of a picture, with the parameter sets
// and prefix SEI in front of it.
static bool h264; // --h264: the stream is Annex-B H.264, not HEVC.
static int trace; // --trace N
static double pace; // --pace FPS
static bool strip_td; // --strip-td
static bool av1; // --av1: the file is IVF with AV1 in it; one IVF frame (a temporal unit) is one access unit.

#ifndef V4L2_PIX_FMT_AV1
#define V4L2_PIX_FMT_AV1 v4l2_fourcc('A', 'V', '0', '1')
#endif

static int load(const char *path) {
	const int fd = open(path, O_RDONLY);
	struct stat st;
	if (fd < 0 || fstat(fd, &st) < 0) {
		printf("ERROR: %s: %s\n", path, strerror(errno));
		return -1;
	}
	data_size = (size_t)st.st_size;
	data = mmap(NULL, data_size, PROT_READ, MAP_PRIVATE, fd, 0);
	close(fd);
	if (data == MAP_FAILED) {
		return -1;
	}
	if (av1) {
		// IVF: a 32-byte header ("DKIF", its length at byte 6), then per frame a size (4 bytes), a time (8) and the data.
		if (data_size < 32 || memcmp(data, "DKIF", 4) != 0) {
			printf("ERROR: %s is not an IVF file\n", path);
			return -1;
		}
		size_t ivf_cap = 0;
		size_t at = data[6] | (data[7] << 8);
		while (at + 12 <= data_size) {
			const size_t size = data[at] | (data[at + 1] << 8) | (data[at + 2] << 16) | ((size_t)data[at + 3] << 24);
			if (at + 12 + size > data_size) {
				break;
			}
			if (n_aus == ivf_cap) {
				ivf_cap = ivf_cap ? ivf_cap * 2 : 256;
				aus = realloc(aus, ivf_cap * sizeof(*aus));
			}
			// --strip-td: without the temporal delimiter in front (0x12 0x00), as a Matroska or MP4 packet has it.
			const size_t skip = strip_td && size > 2 && data[at + 12] == 0x12 && data[at + 13] == 0x00 ? 2 : 0;
			aus[n_aus++] = (struct au){ at + 12 + skip, size - skip };
			max_au = size > max_au ? size : max_au;
			at += 12 + size;
		}
		// The sequence header OBU (type 1) of the first unit.
		for (size_t o = n_aus ? aus[0].off : 0, end = n_aus ? aus[0].off + aus[0].len : 0; o + 2 <= end;) {
			const uint8_t head = data[o];
			size_t at_size = o + 1 + ((head >> 2) & 1), size = 0;
			if (!(head & 2)) {
				break;
			}
			for (int shift = 0; at_size < end; shift += 7) {
				const uint8_t b = data[at_size++];
				size |= (size_t)(b & 0x7f) << shift;
				if (!(b & 0x80)) {
					break;
				}
			}
			if (((head >> 3) & 15) == 1) {
				seq_header = (struct au){ o, at_size + size - o };
				break;
			}
			o = at_size + size;
		}
		printf("stream %s: %zu temporal units, largest %zu bytes, sequence header %zu bytes\n", path, n_aus, max_au, seq_header.len);
		return n_aus ? 0 : -1;
	}
	size_t cap = 0, start = SIZE_MAX;
	bool have_vcl = false;
	size_t i = 0;
	while (i + 5 < data_size) {
		if (!(data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1)) {
			i++;
			continue;
		}
		const size_t sc = i > 0 && data[i - 1] == 0 ? i - 1 : i; // With the leading zero of a 4-byte start code.
		const size_t nal = i + 3;
		int type;
		bool vcl, first_slice, prefix;
		if (h264) {
			type = data[nal] & 0x1f;
			vcl = type >= 1 && type <= 5;
			first_slice = vcl && (data[nal + 1] & 0x80); // first_mb_in_slice is 0.
			prefix = type >= 6 && type <= 9; // SEI, SPS, PPS, AUD.
		} else {
			type = (data[nal] >> 1) & 0x3f;
			vcl = type < 32;
			first_slice = vcl && (data[nal + 2] & 0x80);
			prefix = (type >= 32 && type <= 35) || type == 39; // VPS, SPS, PPS, AUD, prefix SEI.
		}
		if (have_vcl && (prefix || first_slice)) {
			if (n_aus == cap) {
				cap = cap ? cap * 2 : 256;
				aus = realloc(aus, cap * sizeof(*aus));
			}
			aus[n_aus++] = (struct au){ start, sc - start };
			max_au = sc - start > max_au ? sc - start : max_au;
			start = sc;
			have_vcl = false;
		}
		if (start == SIZE_MAX) {
			start = sc;
		}
		have_vcl = have_vcl || vcl;
		i = nal;
	}
	if (start != SIZE_MAX && have_vcl) {
		if (n_aus == cap) {
			aus = realloc(aus, (cap + 1) * sizeof(*aus));
		}
		aus[n_aus++] = (struct au){ start, data_size - start };
		max_au = data_size - start > max_au ? data_size - start : max_au;
	}
	printf("stream %s: %zu access units, largest %zu bytes\n", path, n_aus, max_au);
	return n_aus ? 0 : -1;
}

static int vfd = -1;
static uint32_t n_capture, capture_min, added;
static uint32_t sizeimage, cap_w, cap_h;
static const char *fail = "";

static int queue_capture(uint32_t index) {
	struct v4l2_plane planes[VIDEO_MAX_PLANES] = { 0 };
	struct v4l2_buffer b = { .index = index, .type = CAP_TYPE, .memory = V4L2_MEMORY_MMAP, .m.planes = planes, .length = 1 };
	return xioctl(vfd, VIDIOC_QBUF, &b, "QBUF CAPTURE");
}

// One more CAPTURE buffer; queued when p_queue. 0 when the driver took it.
static int add_buffer(const struct v4l2_format *f, bool p_queue) {
	struct v4l2_create_buffers cb = { .count = 1, .memory = V4L2_MEMORY_MMAP, .format = *f };
	if (xioctl(vfd, VIDIOC_CREATE_BUFS, &cb, "CREATE_BUFS") || cb.count == 0) {
		return -1;
	}
	if (p_queue && queue_capture(cb.index)) {
		return -1;
	}
	n_capture++;
	added++;
	return 0;
}

static int setup_capture(void) {
	struct v4l2_format f = { .type = CAP_TYPE };
	if (xioctl(vfd, VIDIOC_G_FMT, &f, "G_FMT CAPTURE")) {
		return -1;
	}
	if (f.fmt.pix_mp.pixelformat != o.capture) {
		f.fmt.pix_mp.pixelformat = o.capture;
		xioctl(vfd, VIDIOC_S_FMT, &f, "S_FMT CAPTURE");
		f = (struct v4l2_format){ .type = CAP_TYPE };
		xioctl(vfd, VIDIOC_G_FMT, &f, "G_FMT CAPTURE");
	}
	const struct v4l2_pix_format_mplane *pf = &f.fmt.pix_mp;
	sizeimage = pf->plane_fmt[0].sizeimage;
	cap_w = pf->width;
	cap_h = pf->height;
	struct v4l2_control ctrl = { .id = V4L2_CID_MIN_BUFFERS_FOR_CAPTURE };
	capture_min = ioctl(vfd, VIDIOC_G_CTRL, &ctrl) == 0 ? (uint32_t)ctrl.value : 0;
	printf("  source change: CAPTURE %s %ux%u, sizeimage %u, MIN_BUFFERS_FOR_CAPTURE %u\n", fourcc_str(pf->pixelformat), cap_w, cap_h, sizeimage, capture_min);
	// What the driver calls the visible picture (the player takes COMPOSE, then CROP).
	static const struct { uint32_t target; const char *name; } targets[] = {
		{ V4L2_SEL_TGT_COMPOSE, "COMPOSE" }, { V4L2_SEL_TGT_COMPOSE_DEFAULT, "COMPOSE_DEFAULT" },
		{ V4L2_SEL_TGT_CROP, "CROP" }, { V4L2_SEL_TGT_CROP_DEFAULT, "CROP_DEFAULT" },
	};
	for (size_t i = 0; i < sizeof(targets) / sizeof(targets[0]); i++) {
		for (int buf_type = 0; buf_type < 2; buf_type++) {
			struct v4l2_selection sel = { .type = buf_type ? V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE : V4L2_BUF_TYPE_VIDEO_CAPTURE, .target = targets[i].target };
			if (ioctl(vfd, VIDIOC_G_SELECTION, &sel) == 0) {
				printf("  SELECTION %s (%s): %ux%u+%d+%d\n", targets[i].name, buf_type ? "mplane" : "plain", sel.r.width, sel.r.height, sel.r.left, sel.r.top);
			}
		}
	}
	if (pf->pixelformat != o.capture) {
		fail = "capture format refused";
		return -1;
	}
	const uint32_t want = o.initial < 0 ? capture_min + 2 : (o.initial == 0 ? capture_min : (uint32_t)o.initial);
	struct v4l2_requestbuffers rb = { .count = want, .type = CAP_TYPE, .memory = V4L2_MEMORY_MMAP };
	if (xioctl(vfd, VIDIOC_REQBUFS, &rb, "REQBUFS CAPTURE") || rb.count == 0) {
		fail = "REQBUFS CAPTURE";
		return -1;
	}
	n_capture = rb.count > MAX_CAP ? MAX_CAP : rb.count;
	printf("  REQBUFS CAPTURE: asked %u, got %u\n", want, rb.count);
	for (uint32_t i = 0; i < n_capture; i++) {
		if (queue_capture(i)) {
			fail = "QBUF CAPTURE";
			return -1;
		}
	}
	if (o.add_early) {
		for (int i = 0; i < o.add && n_capture < MAX_CAP; i++) {
			if (add_buffer(&f, true)) {
				break;
			}
		}
		printf("  added before STREAMON: %u of %d\n", added, o.add);
	}
	int type = CAP_TYPE;
	if (xioctl(vfd, VIDIOC_STREAMON, &type, "STREAMON CAPTURE")) {
		fail = "STREAMON CAPTURE";
		return -1;
	}
	if (!o.add_early) {
		for (int i = 0; i < o.add && n_capture < MAX_CAP; i++) {
			if (add_buffer(&f, true)) {
				break;
			}
		}
		if (o.add) {
			printf("  added after STREAMON: %u of %d\n", added, o.add);
		}
	}
	return 0;
}

static bool parse_size(const char *v, uint32_t *w, uint32_t *h) {
	return sscanf(v, "%ux%u", w, h) == 2 && *w && *h;
}

int main(int argc, char **argv) {
	for (int i = 1; i < argc; i++) {
		const char *a = argv[i];
		const char *v = i + 1 < argc ? argv[i + 1] : NULL;
		if (!strcmp(a, "--file") && v) {
			o.file = v, i++;
		} else if (!strcmp(a, "--h264")) {
			h264 = true;
		} else if (!strcmp(a, "--av1")) {
			av1 = true;
		} else if (!strcmp(a, "--pace") && v) {
			pace = atof(v), i++;
		} else if (!strcmp(a, "--wait-change")) {
			wait_change = true;
		} else if (!strcmp(a, "--seq-first")) {
			seq_first = true;
		} else if (!strcmp(a, "--refeed")) {
			refeed = true;
		} else if (!strcmp(a, "--settle-ms") && v) {
			settle_ms = atoi(v), i++;
		} else if (!strcmp(a, "--strip-td")) {
			strip_td = true;
		} else if (!strcmp(a, "--trace") && v) {
			trace = atoi(v), i++;
		} else if (!strcmp(a, "--device") && v) {
			o.device = v, i++;
		} else if (!strcmp(a, "--size") && v && parse_size(v, &o.width, &o.height)) {
			i++;
		} else if (!strcmp(a, "--declare") && v && parse_size(v, &o.declare_w, &o.declare_h)) {
			i++;
		} else if (!strcmp(a, "--capture") && v && strlen(v) == 4) {
			o.capture = v4l2_fourcc(v[0], v[1], v[2], v[3]), i++;
		} else if (!strcmp(a, "--initial") && v) {
			o.initial = !strcmp(v, "min") ? 0 : atoi(v), i++;
		} else if (!strcmp(a, "--add") && v) {
			o.add = atoi(v), i++;
		} else if (!strcmp(a, "--add-early")) {
			o.add_early = true;
		} else if (!strcmp(a, "--hold") && v) {
			o.hold = atoi(v), i++;
		} else if (!strcmp(a, "--loops") && v) {
			o.loops = atoi(v), i++;
		} else {
			printf("unknown or incomplete option %s\n", a);
			return 2;
		}
	}
	if (!o.file || !o.width || !o.capture) {
		printf("usage: budget --file clip.hevc --size WxH --capture FOURCC [--declare WxH] [--initial N|min] [--add N] [--add-early] [--hold N] [--loops N]\n"
				"       [--h264] [--av1 (an IVF file) [--strip-td] [--seq-first] [--refeed]] [--wait-change] [--settle-ms N] [--pace FPS] [--trace N]\n");
		return 2;
	}
	if (!o.declare_w) {
		o.declare_w = o.width, o.declare_h = o.height;
	}
	if (load(o.file)) {
		return 2;
	}
	vfd = open(o.device, O_RDWR | O_NONBLOCK | O_CLOEXEC);
	if (vfd < 0) {
		printf("ERROR: open %s: %s\n", o.device, strerror(errno));
		return 2;
	}

	const uint64_t total = (uint64_t)n_aus * (uint64_t)o.loops;
	uint64_t fed = 0, frames = 0, errors = 0, sent = 0, failures = 0;
	int refeeds = 0;
	bool awaiting_key = false;
	double t_first = 0, t_last = 0, t_start = now_s();
	bool capture_ready = false, streaming = false, stop_sent = false, last = false;
	int rc = 1;

	struct v4l2_format f = { .type = OUT_TYPE };
	f.fmt.pix_mp.pixelformat = av1 ? V4L2_PIX_FMT_AV1 : (h264 ? V4L2_PIX_FMT_H264 : V4L2_PIX_FMT_HEVC);
	f.fmt.pix_mp.width = o.declare_w;
	f.fmt.pix_mp.height = o.declare_h;
	f.fmt.pix_mp.num_planes = 1;
	size_t want = max_au + max_au / 8;
	want = want < (1u << 20) ? (1u << 20) : want;
	f.fmt.pix_mp.plane_fmt[0].sizeimage = (uint32_t)((want + 4095) & ~(size_t)4095);
	void *maps[N_OUT];
	size_t lens[N_OUT];
	bool queued[N_OUT] = { 0 };
	uint32_t n_out = 0;
	if (xioctl(vfd, VIDIOC_S_FMT, &f, "S_FMT OUTPUT")) {
		fail = "S_FMT OUTPUT";
		goto done;
	}
	{
		struct v4l2_requestbuffers rb = { .count = N_OUT, .type = OUT_TYPE, .memory = V4L2_MEMORY_MMAP };
		if (xioctl(vfd, VIDIOC_REQBUFS, &rb, "REQBUFS OUTPUT") || rb.count == 0) {
			fail = "REQBUFS OUTPUT";
			goto done;
		}
		n_out = rb.count > N_OUT ? N_OUT : rb.count;
	}
	for (uint32_t i = 0; i < n_out; i++) {
		struct v4l2_plane planes[VIDEO_MAX_PLANES] = { 0 };
		struct v4l2_buffer b = { .index = i, .type = OUT_TYPE, .memory = V4L2_MEMORY_MMAP, .m.planes = planes, .length = VIDEO_MAX_PLANES };
		if (xioctl(vfd, VIDIOC_QUERYBUF, &b, "QUERYBUF")) {
			fail = "QUERYBUF OUTPUT";
			goto done;
		}
		maps[i] = mmap(NULL, planes[0].length, PROT_READ | PROT_WRITE, MAP_SHARED, vfd, planes[0].m.mem_offset);
		lens[i] = planes[0].length;
		if (maps[i] == MAP_FAILED) {
			fail = "mmap OUTPUT";
			goto done;
		}
	}
	{
		struct v4l2_event_subscription sub = { .type = V4L2_EVENT_SOURCE_CHANGE };
		xioctl(vfd, VIDIOC_SUBSCRIBE_EVENT, &sub, "SUBSCRIBE_EVENT");
	}

	uint32_t held[MAX_CAP];
	uint32_t n_held = 0;
	double t_progress = now_s();
	while (!last) {
		const double now = now_s();
		if (now - t_progress > 6.0) {
			fail = capture_ready ? "no picture for 6 s" : "no source change in 6 s";
			break;
		}
		if (now - t_start > 120.0) {
			fail = "over 120 s";
			break;
		}
		// --pace FPS: no more than that many units a second go in, as when a film plays.
		for (uint32_t i = 0; i < n_out && fed < total && (pace <= 0.0 || (double)fed < (now - t_start) * pace + 1.0); i++) {
			if (queued[i]) {
				continue;
			}
			if ((wait_change || seq_first) && !capture_ready && sent > 0) {
				break;
			}
			const bool header_only = seq_first && sent == 0 && seq_header.len > 0;
			const struct au *a = header_only ? &seq_header : &aus[fed % n_aus];
			sent++;
			if (a->len > lens[i]) {
				fail = "an access unit larger than the OUTPUT buffer";
				goto done;
			}
			memcpy(maps[i], data + a->off, a->len);
			struct v4l2_plane planes[1] = { { .bytesused = (uint32_t)a->len, .length = (uint32_t)lens[i] } };
			struct v4l2_buffer b = { .index = i, .type = OUT_TYPE, .memory = V4L2_MEMORY_MMAP, .m.planes = planes, .length = 1 };
			b.timestamp.tv_sec = (time_t)(fed / 1000);
			b.timestamp.tv_usec = (suseconds_t)((fed % 1000) * 1000);
			if (xioctl(vfd, VIDIOC_QBUF, &b, "QBUF OUTPUT")) {
				fail = "QBUF OUTPUT";
				goto done;
			}
			queued[i] = true;
			fed += header_only ? 0 : 1;
		}
		if (!streaming) {
			int type = OUT_TYPE;
			if (xioctl(vfd, VIDIOC_STREAMON, &type, "STREAMON OUTPUT")) {
				fail = "STREAMON OUTPUT";
				goto done;
			}
			streaming = true;
		}
		if (fed == total && !stop_sent && capture_ready) {
			struct v4l2_decoder_cmd cmd = { .cmd = V4L2_DEC_CMD_STOP };
			xioctl(vfd, VIDIOC_DECODER_CMD, &cmd, "DECODER_CMD STOP");
			stop_sent = true;
		}
		for (;;) {
			struct v4l2_plane planes[VIDEO_MAX_PLANES] = { 0 };
			struct v4l2_buffer b = { .type = OUT_TYPE, .memory = V4L2_MEMORY_MMAP, .m.planes = planes, .length = VIDEO_MAX_PLANES };
			if (ioctl(vfd, VIDIOC_DQBUF, &b) < 0) {
				break;
			}
			if (b.index < n_out) {
				queued[b.index] = false;
			}
		}
		struct v4l2_event ev;
		while (ioctl(vfd, VIDIOC_DQEVENT, &ev) == 0) {
			if (ev.type == V4L2_EVENT_SOURCE_CHANGE) {
				if (capture_ready) {
					printf("  a second source change (ignored)\n");
				} else if (setup_capture()) {
					goto done;
				} else {
					capture_ready = true;
					usleep((useconds_t)settle_ms * 1000);
					t_progress = now_s();
				}
			}
		}
		bool got = false;
		while (capture_ready) {
			struct v4l2_plane planes[VIDEO_MAX_PLANES] = { 0 };
			struct v4l2_buffer b = { .type = CAP_TYPE, .memory = V4L2_MEMORY_MMAP, .m.planes = planes, .length = VIDEO_MAX_PLANES };
			if (ioctl(vfd, VIDIOC_DQBUF, &b) < 0) {
				if (errno == EPIPE) {
					last = true;
				}
				break;
			}
			got = true;
			t_progress = now_s();
			if (b.flags & V4L2_BUF_FLAG_LAST) {
				last = true;
			}
			if (trace > 0) {
				// --trace N: the first N CAPTURE buffers as they come out (the time is the number of the unit fed).
				trace--;
				printf("  capture: unit %ld, bytesused %u, flags 0x%x%s%s%s\n", (long)(b.timestamp.tv_sec * 1000 + b.timestamp.tv_usec / 1000), planes[0].bytesused, b.flags,
						b.flags & V4L2_BUF_FLAG_ERROR ? " ERROR" : "", b.flags & V4L2_BUF_FLAG_LAST ? " LAST" : "", b.flags & V4L2_BUF_FLAG_KEYFRAME ? " KEY" : "");
			}
			const bool failed = (b.flags & V4L2_BUF_FLAG_ERROR) && (b.flags & (V4L2_BUF_FLAG_KEYFRAME | V4L2_BUF_FLAG_PFRAME | V4L2_BUF_FLAG_BFRAME));
			if (refeed && failed && ((b.flags & V4L2_BUF_FLAG_KEYFRAME) || !awaiting_key) && refeeds < 8 && !stop_sent) {
				fed = (fed ? (fed - 1) / n_aus : 0) * n_aus;
				awaiting_key = true;
				refeeds++;
			} else if (!(b.flags & V4L2_BUF_FLAG_ERROR) && (b.flags & V4L2_BUF_FLAG_KEYFRAME)) {
				awaiting_key = false;
			}
			failures += failed ? 1 : 0;
			if (b.flags & V4L2_BUF_FLAG_ERROR) {
				errors++;
			} else if (planes[0].bytesused > 0) {
				frames++;
				t_last = t_progress;
				if (!t_first) {
					t_first = t_progress;
				}
			}
			// The player's queue: the newest --hold pictures stay out of the driver.
			held[n_held++] = b.index;
			while (n_held > (uint32_t)o.hold) {
				if (queue_capture(held[0])) {
					fail = "QBUF CAPTURE (requeue)";
					goto done;
				}
				memmove(held, held + 1, --n_held * sizeof(held[0]));
			}
		}
		if (!got) {
			usleep(500);
		}
	}
	if (!*fail && frames + errors < total) {
		fail = "pictures missing";
	}
	rc = *fail ? 1 : 0;

done:;
	const double fps = frames > 1 && t_last > t_first ? (double)(frames - 1) / (t_last - t_first) : 0.0;
	printf("RESULT %s %ux%u declared %ux%u %s: min %u, buffers %u (added %u %s), hold %d: %" PRIu64 " of %" PRIu64 " pictures, %" PRIu64 " errors, %.1f fps, sizeimage %u%s%s\n",
			rc == 0 ? "OK  " : "FAIL", o.width, o.height, o.declare_w, o.declare_h, fourcc_str(o.capture), capture_min, n_capture, added, o.add_early ? "early" : "late", o.hold, frames, total, errors, fps,
			sizeimage, *fail ? " -- " : "", fail);
	printf("FAILED %" PRIu64 " pictures came back as failed (ERROR with a frame type); fed again from the keyframe %d times\n", failures, refeeds);
	if (vfd >= 0) {
		int type = CAP_TYPE;
		ioctl(vfd, VIDIOC_STREAMOFF, &type);
		type = OUT_TYPE;
		ioctl(vfd, VIDIOC_STREAMOFF, &type);
		close(vfd);
	}
	return rc;
}
