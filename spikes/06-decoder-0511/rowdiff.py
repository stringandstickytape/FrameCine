#!/usr/bin/env python3
"""Where two yuv420p10le frames differ, by row. Plain Python (the headset has no numpy).
usage: rowdiff.py REF.yuv TEST.yuv WIDTH HEIGHT"""
import sys

ref_path, test_path, w, h = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
planes = [("Y", w, h), ("Cb", w // 2, h // 2), ("Cr", w // 2, h // 2)]
with open(ref_path, "rb") as fr, open(test_path, "rb") as ft:
    for name, pw, ph in planes:
        row_bytes = pw * 2
        bad_rows = []
        bad_samples = 0
        first_cols = None
        for y in range(ph):
            a = fr.read(row_bytes)
            b = ft.read(row_bytes)
            if len(a) != row_bytes or len(b) != row_bytes:
                print(f"{name}: short read at row {y} (ref {len(a)}, test {len(b)} of {row_bytes})")
                sys.exit(1)
            if a != b:
                bad_rows.append(y)
                cols = [x for x in range(pw) if a[2 * x:2 * x + 2] != b[2 * x:2 * x + 2]]
                bad_samples += len(cols)
                if first_cols is None:
                    first_cols = (y, cols[0], cols[-1], len(cols))
        total = pw * ph
        if not bad_rows:
            print(f"{name} {pw}x{ph}: identical ({total} samples)")
            continue
        # Runs of bad rows, to see bands.
        runs = []
        start = prev = bad_rows[0]
        for y in bad_rows[1:]:
            if y != prev + 1:
                runs.append((start, prev))
                start = y
            prev = y
        runs.append((start, prev))
        shown = ", ".join(f"{a}-{b}" for a, b in runs[:12]) + (" ..." if len(runs) > 12 else "")
        print(f"{name} {pw}x{ph}: {bad_samples} of {total} samples differ ({100.0 * bad_samples / total:.2f} %), "
              f"{len(bad_rows)} rows in {len(runs)} run(s): {shown}; first bad row {first_cols[0]} "
              f"cols {first_cols[1]}-{first_cols[2]} ({first_cols[3]} samples); "
              f"samples before first bad row: {first_cols[0] * pw}")
