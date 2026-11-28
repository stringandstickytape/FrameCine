// Packs one flora texture for the app (app/environments/flora, docs/environments/flora.md): every mip level, made
// beforehand by tools/flora/export_flora.py (coverage-keeping alpha for cut-outs), in one raw RGBA8 file; a .mtex
// file out with each level compressed as ASTC 4 x 4 or 8 x 8, laid out as the engine's Image keeps FORMAT_ASTC_4x4 /
// FORMAT_ASTC_8x8 with mipmaps. The app reads the file with FileAccess and hands the bytes to Image.create_from_data()
// (scripts/env/flora/flora_library.gd), so the headset's GPU samples the blocks as they are.
//
// Unlike tools/materials/mtex_pack (which makes its own box mips and drops alpha) this keeps alpha: leaf cards and
// impostors are cut out by it.
//
// Built against the engine's own copy of the encoder (thirdparty/astcenc of the fork, Apache 2.0) by
// tools/flora/make-packer.sh.
//
//   flora_pack KIND BLOCK WIDTH HEIGHT LEVELS IN.rgba OUT.mtex [EFFORT]
//     KIND    colour  sRGB colour with linear alpha
//             data    linear channels (impostor normals and canopy occlusion)
//     BLOCK   4 or 8
//     LEVELS  how many mip levels IN.rgba holds, from WIDTH x HEIGHT halving (each side at least 1) to 1 x 1
//     EFFORT  the encoder's effort, 0..100 (default 98, its "thorough")
//
// .mtex layout (little endian), as scripts/env/material_library.gd reads it: "MTEX", version 1, block width and height
// (u16 each), width, height, mip count, flags (1 = sRGB colour, 4 = alpha used), data size, then the levels from the
// largest down.

#include "astcenc.h"

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <thread>
#include <vector>

namespace {

void put32(std::vector<uint8_t> &b, uint32_t v) {
	for (int i = 0; i < 4; i++) {
		b.push_back(uint8_t(v >> (8 * i)));
	}
}

int fail(const std::string &why) {
	std::fprintf(stderr, "flora_pack: %s\n", why.c_str());
	return 1;
}

} // namespace

int main(int argc, char **argv) {
	if (argc < 8) {
		std::fprintf(stderr, "usage: flora_pack colour|data 4|8 WIDTH HEIGHT LEVELS IN.rgba OUT.mtex [EFFORT]\n");
		return 2;
	}
	const std::string kind = argv[1];
	const unsigned block = unsigned(std::atoi(argv[2]));
	const unsigned w = unsigned(std::atoi(argv[3]));
	const unsigned h = unsigned(std::atoi(argv[4]));
	const unsigned levels = unsigned(std::atoi(argv[5]));
	const float effort = argc > 8 ? float(std::atof(argv[8])) : ASTCENC_PRE_THOROUGH;
	const bool srgb = kind == "colour";
	if (!srgb && kind != "data") {
		return fail("kind must be colour or data");
	}
	if (block != 4 && block != 8) {
		return fail("block must be 4 or 8");
	}
	if (w == 0 || h == 0 || w > 8192 || h > 8192 || levels == 0 || levels > 16) {
		return fail("bad size");
	}
	std::vector<unsigned> lw, lh;
	size_t total = 0;
	unsigned cw = w, ch = h;
	for (unsigned i = 0; i < levels; i++) {
		lw.push_back(cw);
		lh.push_back(ch);
		total += size_t(cw) * ch * 4;
		cw = std::max(1u, cw >> 1);
		ch = std::max(1u, ch >> 1);
	}
	if (lw.back() != 1 || lh.back() != 1) {
		return fail("the levels must run down to 1 x 1");
	}
	FILE *f = std::fopen(argv[6], "rb");
	if (!f) {
		return fail(std::string("can't open ") + argv[6]);
	}
	std::vector<uint8_t> raw(total);
	size_t got = std::fread(raw.data(), 1, raw.size(), f);
	std::fclose(f);
	if (got != raw.size()) {
		return fail("input is not the levels' bytes");
	}

	astcenc_config config;
	astcenc_profile profile = srgb ? ASTCENC_PRF_LDR_SRGB : ASTCENC_PRF_LDR;
	if (astcenc_config_init(profile, block, block, 1, effort, 0, &config) != ASTCENC_SUCCESS) {
		return fail("encoder config");
	}
	unsigned threads = std::max(1u, std::thread::hardware_concurrency());
	astcenc_context *ctx = nullptr;
	astcenc_error err = astcenc_context_alloc(&config, threads, &ctx);
	if (err != ASTCENC_SUCCESS) {
		return fail(std::string("encoder context: ") + astcenc_get_error_string(err));
	}
	astcenc_swizzle swizzle{ ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A };

	std::vector<uint8_t> data;
	size_t offset = 0;
	for (unsigned i = 0; i < levels; i++) {
		void *slice = raw.data() + offset;
		offset += size_t(lw[i]) * lh[i] * 4;
		astcenc_image img{ lw[i], lh[i], 1, ASTCENC_TYPE_U8, &slice };
		size_t blocks = size_t((lw[i] + block - 1) / block) * ((lh[i] + block - 1) / block);
		std::vector<uint8_t> out(blocks * 16);
		std::vector<std::thread> pool;
		std::vector<astcenc_error> errors(threads, ASTCENC_SUCCESS);
		for (unsigned t = 0; t < threads; t++) {
			pool.emplace_back([&, t]() {
				errors[t] = astcenc_compress_image(ctx, &img, &swizzle, out.data(), out.size(), t);
			});
		}
		for (std::thread &t : pool) {
			t.join();
		}
		for (astcenc_error e : errors) {
			if (e != ASTCENC_SUCCESS) {
				return fail(std::string("compress: ") + astcenc_get_error_string(e));
			}
		}
		astcenc_compress_reset(ctx);
		data.insert(data.end(), out.begin(), out.end());
	}
	astcenc_context_free(ctx);

	std::vector<uint8_t> file = { 'M', 'T', 'E', 'X' };
	put32(file, 1);
	put32(file, block | (block << 16));
	put32(file, w);
	put32(file, h);
	put32(file, levels);
	put32(file, (srgb ? 1u : 0u) | 4u);
	put32(file, uint32_t(data.size()));
	file.insert(file.end(), data.begin(), data.end());
	FILE *o = std::fopen(argv[7], "wb");
	if (!o || std::fwrite(file.data(), 1, file.size(), o) != file.size()) {
		return fail(std::string("can't write ") + argv[7]);
	}
	std::fclose(o);
	return 0;
}
