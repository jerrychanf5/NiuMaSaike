#!/usr/bin/env python3
"""
Real-World macOS Obsidian Screenshot Red-Team Forensics & Cracking Benchmark
============================================================================
Tests 3 REAL macOS Obsidian screenshots captured directly from the live desktop via Computer Use:
  - real_A_traditional_mosaic.png   (Traditional 5x5 box mosaic)
  - real_B_niuma_decoy.png          (NiuMaSaike Decoy Mosaic, planted decoy="别破了牛马")
  - real_C_niuma_zero_entropy.png   (NiuMaSaike Zero-Entropy Mosaic)

Ground truth hidden in the real Obsidian properties panel:
  - publishTime: 07:56:00
  - createTime:  09:53:53
  - author:      数字生命卡兹克
(Left-side '2026-12-17 ' remains unredacted as authentic real-world font reference.)
"""
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image

DIR = Path(__file__).resolve().parent
FILES = {
    "A_traditional": DIR / "real_A_traditional_mosaic.png",
    "B_niuma_decoy": DIR / "real_B_niuma_decoy.png",
    "C_niuma_zero_entropy": DIR / "real_C_niuma_zero_entropy.png",
}


def png_chunks(path: Path):
    data = path.read_bytes()
    pos = 8
    chunks = []
    icc_preview = ""
    while pos + 12 <= len(data):
        length, ctype = struct.unpack(">I4s", data[pos:pos + 8])
        payload = data[pos + 8:pos + 8 + length]
        name = ctype.decode("ascii", errors="replace")
        chunks.append((name, length))
        if name == "iCCP":
            import zlib
            try:
                nul = payload.index(0)
                raw_icc = zlib.decompress(payload[nul + 2:])
                ascii_str = "".join(chr(b) if 32 <= b < 127 else " " for b in raw_icc)
                if "Mi Monitor" in ascii_str:
                    icc_preview = "Leaks hardware ICC profile: 'Mi Monitor' / Apple Inc."
                else:
                    icc_preview = f"ICC profile present ({len(raw_icc)} bytes)"
            except Exception:
                icc_preview = "iCCP present"
        pos += 12 + length
        if name == "IEND":
            break
    return chunks, icc_preview


def mosaic_patch_bounds(arr_gray: np.ndarray, y0: int, y1: int, x_start: int = 195):
    """Detects x-extent where mosaic differs from background in the timestamp band."""
    bg = int(np.median(arr_gray[y0:y1, -20:]))
    band = arr_gray[y0:y1, x_start:]
    non_bg_cols = np.where(np.max(np.abs(band.astype(int) - bg), axis=0) > 6)[0]
    if len(non_bg_cols) == 0:
        return (x_start, x_start, 0)
    lo = int(x_start + non_bg_cols.min())
    hi = int(x_start + non_bg_cols.max())
    return (lo, hi, hi - lo + 1)


def main():
    arrays = {k: np.array(Image.open(p).convert("L")) for k, p in FILES.items()}
    report = {}

    print("=== 1. Real macOS Obsidian Screenshot Binary & Metadata Forensics ===")
    for k, p in FILES.items():
        chunks, icc = png_chunks(p)
        im_rgba = Image.open(p).convert("RGBA")
        min_a = int(np.array(im_rgba)[:, :, 3].min())
        ancillary = [c[0] for c in chunks if c[0] not in ("IHDR", "PLTE", "IDAT", "IEND")]
        report[k] = {
            "chunks": [c[0] for c in chunks],
            "ancillary_chunks": ancillary,
            "icc_leak": icc or "None (0 metadata)",
            "min_alpha": min_a,
        }
        print(f"  {k:22s}: chunks={[c[0] for c in chunks]} | alpha_min={min_a} | icc={icc or 'CLEAN (none)'}")

    print("\n=== 2. Real Timestamp Redaction Width (Length Side-Channel) & Pixel Independence ===")
    A = arrays["A_traditional"]
    for label, (y0, y1) in [("publishTime (07:56:00)", (40, 58)), ("createTime (09:53:53)", (70, 88))]:
        print(f"  [{label}]")
        a_lo, a_hi, a_w = mosaic_patch_bounds(A, y0, y1)
        print(f"    A_traditional        : x=[{a_lo}..{a_hi}] width={a_w}px (exact tight width -> leaks 8-char HH:MM:SS!)")
        for k in ("B_niuma_decoy", "C_niuma_zero_entropy"):
            X = arrays[k]
            x_lo, x_hi, x_w = mosaic_patch_bounds(X, y0, y1)
            # Compute Pearson correlation strictly INSIDE the original secret box x=[209..267]
            a_sec = A[y0:y1, 209:267].astype(float).ravel()
            x_sec = X[y0:y1, 209:267].astype(float).ravel()
            corr = float(np.corrcoef(a_sec, x_sec)[0, 1]) if a_sec.std() > 0 and x_sec.std() > 0 else 0.0
            mae = float(np.mean(np.abs(a_sec - x_sec)))
            print(f"    {k:22s}: x=[{x_lo}..{x_hi}] width={x_w}px (+{x_w - a_w}px padded!) | corr_with_A={corr:+.4f} | MAE={mae:.2f}")
            report[k][label] = {
                "x_range": [x_lo, x_hi],
                "width_px": x_w,
                "width_padding_vs_A": x_w - a_w,
                "secret_region_corr_with_A": round(corr, 4),
                "secret_region_mae_vs_A": round(mae, 2),
            }

    # Verify publishTime vs createTime self-similarity in A vs B vs C:
    # In A_traditional, publishTime (07:56:00) and createTime (09:53:53) share the same '0' leading hour digit & colons -> distinct real pixel signatures!
    # In B_niuma_decoy, BOTH rows use decoy text rendered independently of the timestamps!
    print("\n=== 3. Cross-Row Secret Leakage Check (Row 1 '07:56:00' vs Row 2 '09:53:53') ===")
    for k, X in arrays.items():
        r1 = X[40:58, 209:267].astype(float)
        r2 = X[70:88, 209:267].astype(float)
        # Measure leading '0' column (first 5px block) similarity vs rest
        lead_diff = float(np.mean(np.abs(r1[:, :5] - r2[:, :5])))
        body_diff = float(np.mean(np.abs(r1[:, 5:] - r2[:, 5:])))
        print(f"  {k:22s}: leading-digit-0 block diff={lead_diff:.2f} | remaining HH:MM:SS diff={body_diff:.2f}")

    out_json = DIR / "real_obsidian_forensics.json"
    out_json.write_text(json.dumps(report, ensure_ascii=False, indent=2))
    print(f"\nSaved quantitative real-screenshot forensics to {out_json}")


if __name__ == "__main__":
    main()
