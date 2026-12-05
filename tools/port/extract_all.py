#!/usr/bin/env python3
"""从 GBA ROM 全量解包视觉素材为 1× PNG，完成聚类去重、拼图导出与 Kaggle 批处理重绘准备。

覆盖 ROM 全部主要图形资产表与代码直引视觉资产:
  1. 0x9123c   场景背景 (BG_*, 含 240x256 prolog01, 4bpp, 跳过纯黑占位 bb)
  2. 0x9143c   剧情事件 CG / 序章 / 10 尾声 (含竖向长图 160x176..256, 8bpp, 跳过 dammy)
  3. 0x9103c / 0x922ec / 代码池 / 0x9c9d0  UI 框、标题 Logo、城镇行动地图、换装网购/画廊/声音界面、存档/履历、片尾职员表
  4. C14 + g7 + g15 + g8/g6a/g6b + 唤醒之眼 (eye_wake 30 帧合图)
  5. 0x9256c   小唧 18 套立绘服装合成与 4 组表情差分 (附 exact canvas_bbox 对齐坐标)
  6. 0x9e110   小唧 19 帧特写唇形/眨眼 + 0x9de0c/0x9df64 片头手部 28 帧 + 0x523fc0 17 帧标题胶囊
  7. 0x92a68   18 位角色对话框头像全帧 (KAO_*_aob, 74 帧, 4bpp OAM RGBA)
  8. 0x1270c + 0x149ec..0x15bc0  早操小游戏背景/HUD 与全部 22 组丝茉茉/秀树动作动画 (246 帧)

用法:
  python -B tools/port/extract_all.py [--no-waifu2x] [--zip] [--split-mb 22]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.lzscan import lz77

ROM_PATH = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
DEFAULT_OUT = ROOT / "local" / "port" / "assets_extracted"
WAIFU2X_DEFAULT = ROOT / "local" / "dl" / "up" / "waifu2x" / "waifu2x-ncnn-vulkan-20220728-windows" / "waifu2x-ncnn-vulkan.exe"
FONT_PATH = ROOT / "port" / "fonts" / "NotoSansSC-VF.ttf"

OAM_SIZES = {
    (0, 0): (8, 8), (0, 1): (16, 16), (0, 2): (32, 32), (0, 3): (64, 64),
    (1, 0): (16, 8), (1, 1): (32, 8), (1, 2): (32, 16), (1, 3): (64, 32),
    (2, 0): (8, 16), (2, 1): (8, 32), (2, 2): (16, 32), (2, 3): (32, 64),
}


def load_blob(rom: bytes, addr_or_off: int) -> bytes:
    """Decompress LZ77 blob or strictly slice uncompressed Type 1/2/3/4 ROM blocks."""
    off = addr_or_off - 0x08000000 if addr_or_off >= 0x08000000 else addr_or_off
    if rom[off] == 0x10:
        res = lz77(rom, off)
        if res is not None:
            return res[0]
    kind = struct.unpack_from("<I", rom, off)[0]
    if kind == 1:
        cnt = struct.unpack_from("<H", rom, off + 4)[0]
        bpp8 = (rom[off + 6] == 1)
        return rom[off : off + 8 + cnt * (64 if bpp8 else 32)]
    if kind == 2:
        w, h = rom[off + 8], rom[off + 9]
        cnt = (w * h) if (w in (32, 64) and h in (32, 64)) else 1024
        return rom[off : off + 12 + cnt * 2]
    if kind == 3:
        cnt = struct.unpack_from("<I", rom, off + 4)[0]
        return rom[off : off + 8 + cnt * 2]
    if kind == 4:
        nf = struct.unpack_from("<H", rom, off + 4)[0]
        if nf <= 1:
            n_spr = struct.unpack_from("<H", rom, off + 0x0E)[0]
            return rom[off : off + 0x10 + n_spr * 6]
        end_off = 0x0C + nf * 2
        for fi in range(nf):
            fo = struct.unpack_from("<H", rom, 0x0C + fi * 2)[0] * 2
            ns = struct.unpack_from("<H", rom, off + fo)[0]
            end_off = max(end_off, fo + 2 + ns * 6)
        return rom[off : off + end_off]
    return rom[off:]


def read_ascii(rom: bytes, addr: int) -> str:
    off = addr - 0x08000000 if addr >= 0x08000000 else addr
    z = rom.find(0, off, off + 64)
    raw = rom[off:z if z >= 0 else off + 32]
    return raw.decode("ascii", errors="replace").strip()


def gba_rgb(c: int) -> tuple[int, int, int]:
    return ((c & 31) * 8, ((c >> 5) & 31) * 8, ((c >> 10) & 31) * 8)


def decode_palette(rom: bytes, addr_or_off: int) -> list[tuple[int, int, int]]:
    pb = load_blob(rom, addr_or_off)
    kind, cnt = struct.unpack_from("<II", pb, 0)
    if kind != 3 or not (1 <= cnt <= 256):
        off = addr_or_off - 0x08000000 if addr_or_off >= 0x08000000 else addr_or_off
        raise ValueError(f"Unexpected palette header at {off:#x}: {(kind, cnt)}")
    cols = struct.unpack_from(f"<{cnt}H", pb, 8)
    return [gba_rgb(c) for c in cols]


def render_bg_tilemap(
    mb: bytes,
    tb: bytes,
    pcols: list[tuple[int, int, int]],
    *,
    fixed_cutin_box: bool = False,
    transparent_bg0: bool = False,
) -> Image.Image:
    """Render a Type 2 tilemap + Type 1 tileset + Type 3 palette cleanly across full height."""
    bpp8 = (tb[6] == 1)
    tiles = tb[8:]
    w_t = mb[8] if len(mb) > 8 else 32
    stride = w_t if w_t in (32, 64) else 32
    n_words = min((len(mb) - 12) // 2, 2048)
    entries = struct.unpack_from(f"<{n_words}H", mb, 12)
    rows_total = max(1, (n_words + stride - 1) // stride)
    cols_total = min(30, stride) if stride == 32 else stride

    from collections import Counter
    off_tids = [
        entries[ty * stride + tx] & 0x3FF
        for ty in range(20, min(30, rows_total))
        for tx in range(cols_total)
        if ty * stride + tx < n_words
    ]
    off_dom_tid = Counter(off_tids).most_common(1)[0][0] if off_tids else 0
    off_is_uniform = bool(off_tids) and (len(set(off_tids) - {0}) <= 1)
    fill0 = entries[0] & 0x3FF

    mode = "RGBA" if transparent_bg0 else "RGB"
    img = Image.new(mode, (cols_total * 8, rows_total * 8), (0, 0, 0, 0) if transparent_bg0 else (0, 0, 0))
    px = img.load()
    non_fill_by_row: dict[int, list[int]] = {}

    for ty in range(rows_total):
        for tx in range(cols_total):
            idx = ty * stride + tx
            if idx >= n_words:
                continue
            e = entries[idx]
            tid = e & 0x3FF
            is_fill = (tid == 0) or (tid == off_dom_tid and (off_is_uniform or fill0 == off_dom_tid))
            if not is_fill:
                non_fill_by_row.setdefault(ty, []).append(tx)
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            bank = (e >> 12) & 0xF
            for y in range(8):
                for x in range(8):
                    sx = 7 - x if hf else x
                    sy = 7 - y if vf else y
                    if bpp8:
                        t_off = tid * 64 + sy * 8 + sx
                        ci = tiles[t_off] if t_off < len(tiles) else 0
                    else:
                        t_off = tid * 32 + sy * 4 + sx // 2
                        b = tiles[t_off] if t_off < len(tiles) else 0
                        ci = (b >> 4) if sx & 1 else (b & 0xF)
                        if ci:
                            ci = bank * 16 + ci
                    if transparent_bg0 and ci == 0:
                        continue
                    r, g, b_c = pcols[ci] if ci < len(pcols) else (0, 0, 0)
                    px[tx * 8 + x, ty * 8 + y] = (r, g, b_c, 255) if transparent_bg0 else (r, g, b_c)

    if fixed_cutin_box:
        return img.crop((40, 16, 200, 136))

    # Strip off-screen rows >= 20 whenever rows 20..29 hold only uniform fill (clears row-31 metadata specks)
    if off_is_uniform:
        non_fill_by_row = {r: v for r, v in non_fill_by_row.items() if r < 20}
    elif 31 in non_fill_by_row and 30 not in non_fill_by_row and any(r < 30 for r in non_fill_by_row):
        del non_fill_by_row[31]

    non_fill_coords = [(tx, ty) for ty, txs in non_fill_by_row.items() for tx in txs]
    if non_fill_coords:
        xs = [x for x, _ in non_fill_coords]
        ys = [y for _, y in non_fill_coords]
        w_t_box = max(xs) - min(xs) + 1
        h_t_box = max(ys) - min(ys) + 1
        # Snap near-standard 20x15 boxes cleanly when content stays within 160px height
        if w_t_box <= 20 and h_t_box <= 15 and min(xs) >= 4 and max(xs) <= 25 and max(ys) < 20:
            x0 = 5 if (min(xs) <= 5 and max(xs) <= 24) else min(xs)
            y0 = 0 if max(ys) <= 14 else min(ys)
            if y0 + 15 <= rows_total and x0 + 20 <= cols_total:
                return img.crop((x0 * 8, y0 * 8, (x0 + 20) * 8, (y0 + 15) * 8))
        return img.crop((min(xs) * 8, min(ys) * 8, (max(xs) + 1) * 8, (max(ys) + 1) * 8))
    return img.crop((0, 0, min(240, cols_total * 8), min(160, rows_total * 8)))


def composite_oam_frame(
    canvas: Image.Image,
    oam: bytes,
    tb: bytes,
    pcols: list[tuple[int, int, int]],
    frame_idx: int = 0,
    ox: int = 128,
    oy: int = 128,
) -> bool:
    """Blit one frame of a Type 4 OAM sprite block onto an RGBA canvas."""
    n1 = struct.unpack_from("<H", oam, 4)[0]
    if frame_idx >= n1:
        return False
    uoff = 0x0E if n1 == 1 else struct.unpack_from("<H", oam, 0x0C + frame_idx * 2)[0] * 2
    if uoff + 2 > len(oam):
        return False
    n_spr = struct.unpack_from("<H", oam, uoff)[0]
    if n_spr == 0 or uoff + 2 + n_spr * 6 > len(oam):
        return False

    bpp8 = (tb[6] == 1)
    tiles = tb[8:]
    px = canvas.load()
    cw, ch = canvas.size

    for i in range(n_spr - 1, -1, -1):
        a0, a1, a2 = struct.unpack_from("<HHH", oam, uoff + 2 + i * 6)
        y = a0 & 0xFF
        if y >= 128:
            y -= 256
        x = a1 & 0x1FF
        if x >= 256:
            x -= 512
        shape = (a0 >> 14) & 3
        size = (a1 >> 14) & 3
        w, h = OAM_SIZES.get((shape, size), (8, 8))
        tid = a2 & 0x3FF
        bank = (a2 >> 12) & 0xF
        hf = (a1 >> 12) & 1
        vf = (a1 >> 13) & 1
        spr_bpp8 = bool((a0 >> 13) & 1) or bpp8

        for ty in range(h // 8):
            for tx in range(w // 8):
                if spr_bpp8:
                    byte_off = tid * 32 + (ty * (w // 8) + tx) * 64
                else:
                    byte_off = (tid + ty * (w // 8) + tx) * 32
                for yy in range(8):
                    for xx in range(8):
                        if spr_bpp8:
                            idx_off = byte_off + yy * 8 + xx
                            ci = tiles[idx_off] if idx_off < len(tiles) else 0
                        else:
                            idx_off = byte_off + yy * 4 + xx // 2
                            b = tiles[idx_off] if idx_off < len(tiles) else 0
                            ci = (b >> 4) if xx & 1 else (b & 0xF)
                            if ci:
                                ci = bank * 16 + ci
                        if ci == 0:
                            continue
                        ftx = (w // 8 - 1 - tx) if hf else tx
                        fty = (h // 8 - 1 - ty) if vf else ty
                        ax = ox + x + ftx * 8 + (7 - xx if hf else xx)
                        ay = oy + y + fty * 8 + (7 - yy if vf else yy)
                        if 0 <= ax < cw and 0 <= ay < ch:
                            r, g, b_c = pcols[ci] if ci < len(pcols) else (0, 0, 0)
                            px[ax, ay] = (r, g, b_c, 255)
    return True


def render_oam_frame_with_bbox(
    oam: bytes,
    tb: bytes,
    pcols: list[tuple[int, int, int]],
    frame_idx: int = 0,
) -> tuple[Image.Image, tuple[int, int, int, int]] | None:
    """Decode one OAM frame and also return its [x0, y0, x1, y1] box on the shared 256x256 canvas."""
    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    if not composite_oam_frame(canvas, oam, tb, pcols, frame_idx):
        return None
    bb = canvas.getbbox()
    return (canvas.crop(bb), bb) if bb else None


def render_oam_frame(oam: bytes, tb: bytes, pcols: list[tuple[int, int, int]], frame_idx: int = 0) -> Image.Image | None:
    """Decode one frame of a Type 4 OAM sprite block cropped to its tight alpha bbox."""
    res = render_oam_frame_with_bbox(oam, tb, pcols, frame_idx)
    return res[0] if res else None


def structural_signature(img: Image.Image) -> tuple[np.ndarray, np.ndarray]:
    """Palette-invariant normalized luminance + Sobel edge signature for deduplication."""
    g = np.asarray(img.convert("L").resize((40, 30), Image.Resampling.BILINEAR), dtype=np.float32)
    # Normalize mean/std so day vs night palette shifts still cluster together
    g_norm = (g - g.mean()) / (g.std() + 1e-5)
    gx = np.abs(np.diff(g_norm, axis=1, prepend=g_norm[:, :1]))
    gy = np.abs(np.diff(g_norm, axis=0, prepend=g_norm[:1, :]))
    edge = np.hypot(gx, gy)
    edge = edge / (np.linalg.norm(edge) + 1e-6)
    return g_norm.flatten(), edge.flatten()


def cluster_images(items: list[dict], raw_dir: Path) -> list[list[dict]]:
    """Group items into visual composition clusters (base + day/night/expression variants)."""
    sigs = []
    for it in items:
        im = Image.open(raw_dir / it["raw_rel"])
        sigs.append(structural_signature(im))

    used = [False] * len(items)
    clusters: list[list[dict]] = []
    for i in range(len(items)):
        if used[i]:
            continue
        used[i] = True
        grp = [items[i]]
        gi, ei = sigs[i]
        for j in range(i + 1, len(items)):
            if used[j] or items[i]["size"] != items[j]["size"]:
                continue
            gj, ej = sigs[j]
            edge_cos = float(np.dot(ei, ej))
            lum_mae = float(np.mean(np.abs(gi - gj)))
            if edge_cos >= 0.78 or (edge_cos >= 0.65 and lum_mae < 0.45):
                used[j] = True
                grp.append(items[j])
        clusters.append(grp)
    return clusters


def make_contact_sheets(items: list[dict], raw_dir: Path, sheet_dir: Path, prefix: str, cols: int = 6, per_sheet: int = 36) -> list[str]:
    sheet_dir.mkdir(parents=True, exist_ok=True)
    font = ImageFont.truetype(str(FONT_PATH), 14) if FONT_PATH.exists() else ImageFont.load_default()
    tw, th = 220, 175
    pad = 10
    paths = []
    for s_idx in range(0, len(items), per_sheet):
        chunk = items[s_idx:s_idx + per_sheet]
        rows = math.ceil(len(chunk) / cols)
        sheet = Image.new("RGB", (cols * (tw + pad) + pad, rows * (th + pad) + pad), (20, 22, 28))
        draw = ImageDraw.Draw(sheet)
        for idx, it in enumerate(chunk):
            r, c = divmod(idx, cols)
            x0 = pad + c * (tw + pad)
            y0 = pad + r * (th + pad)
            im = Image.open(raw_dir / it["raw_rel"]).convert("RGBA")
            bg_box = Image.new("RGBA", (tw, th - 36), (34, 38, 48, 255))
            im.thumbnail((tw - 8, th - 42), Image.Resampling.NEAREST)
            bx = (bg_box.width - im.width) // 2
            by = (bg_box.height - im.height) // 2
            bg_box.alpha_composite(im, (bx, by))
            sheet.paste(bg_box.convert("RGB"), (x0, y0))
            tag = f"{it['id']} [G{it.get('cluster_id', '-')}{'*' if it.get('is_cluster_rep') else ''}]"
            draw.text((x0 + 4, y0 + th - 32), tag[:28], font=font, fill=(240, 236, 220))
            draw.text((x0 + 4, y0 + th - 16), f"{it['size'][0]}x{it['size'][1]} {it.get('note', '')[:22]}", font=font, fill=(155, 185, 225))
        out_p = sheet_dir / f"{prefix}_{s_idx // per_sheet + 1:02d}.png"
        sheet.save(out_p)
        paths.append(str(out_p.relative_to(sheet_dir.parent)))
    return paths


def run_waifu2x_batch(exe: Path, src_files: list[tuple[Path, Path]]) -> None:
    for i, (src, dst) in enumerate(src_files, 1):
        dst.parent.mkdir(parents=True, exist_ok=True)
        if dst.exists():
            continue
        cp = subprocess.run(
            [str(exe), "-i", str(src), "-o", str(dst), "-n", "0", "-s", "4", "-m", "models-upconv_7_anime_style_art_rgb"],
            capture_output=True, text=True,
        )
        if cp.returncode != 0 or not dst.exists():
            raise RuntimeError(f"waifu2x failed on {src}: {cp.stderr[-300:]}")
        if i % 25 == 0 or i == len(src_files):
            print(f"  waifu2x: {i}/{len(src_files)} done", flush=True)


def write_kaggle_template(pack_dir: Path) -> None:
    script = '''"""Kaggle 2x Tesla T4 Headless Batch AI Redraw Runner (Muse Reference Script).

Uploads expected:
  kaggle_pack_input.zip unzipped to /kaggle/working/pack/
    - input_4x/01_bg/...
    - input_4x/02_cg/...
    - input_4x/02_prologue/...
    - input_4x/02_end/...
    - input_4x/03_c14/...
    - input_4x/03_c14_anim/...
    - manifest.json

Recommended Model Stack (fp16 on T4 16GB):
  - Base: Illustrious-XL or NoobAI-XL (SDXL fp16)
  - ControlNet: xinsir/controlnet-tile-sdxl-1.0 (or union-sdxl-1.0)
  - Optional Style LoRA: CLAMP / Chobits 2002 anime style (weight 0.35-0.45)

Runs two independent worker processes on cuda:0 and cuda:1 in parallel.
Pass CLUSTER_FILTER=base to do cluster representatives first, or all (default).
"""
import json, os, subprocess, sys
from pathlib import Path

PACK_DIR = Path("/kaggle/working/pack")
OUT_DIR = Path("/kaggle/working/redraw_out")


def worker(gpu_id: int, jobs: list[dict]):
    os.environ["CUDA_VISIBLE_DEVICES"] = str(gpu_id)
    import torch
    from PIL import Image
    from diffusers import StableDiffusionXLControlNetImg2ImgPipeline, ControlNetModel

    BASE_MODEL = os.environ.get("SDXL_BASE", "OnomaAIResearch/Illustrious-xl-early-release-v0")
    CN_MODEL = os.environ.get("SDXL_CN", "xinsir/controlnet-tile-sdxl-1.0")
    cn = ControlNetModel.from_pretrained(CN_MODEL, torch_dtype=torch.float16)
    pipe = StableDiffusionXLControlNetImg2ImgPipeline.from_pretrained(
        BASE_MODEL, controlnet=cn, torch_dtype=torch.float16, variant="fp16"
    ).to("cuda")
    pipe.enable_vae_slicing()

    neg = (
        "lowres, bad anatomy, bad hands, extra fingers, missing fingers, text, watermark, "
        "signature, subtitle, speech bubble, modern 3d, photorealistic, blurry, jpeg artifacts, dithering"
    )
    for idx, job in enumerate(jobs, 1):
        src_p = PACK_DIR / job["waifu4x_rel"]
        out_p = OUT_DIR / job["redraw_rel"]
        out_p.parent.mkdir(parents=True, exist_ok=True)
        if out_p.exists():
            continue
        img = Image.open(src_p).convert("RGB")
        # Dynamic SDXL buckets & aspect-preserving HD sizes (handles 3:2, 4:3, and tall 240x256 / 160x256 scenes)
        target = tuple(job.get("sdxl_size") or ((1216, 832) if job["aspect"] == "3:2" else (1152, 864)))
        init_img = img.resize(target, Image.Resampling.LANCZOS)
        cn_scale = 0.78 if job["category"] == "03_c14_anim" else 0.65
        seed = 20020927 + int(job.get("cluster_id") or 0)
        res = pipe(
            prompt=job["prompt_hint"],
            negative_prompt=neg,
            image=init_img,
            control_image=init_img,
            strength=float(job["recommended_denoise"]),
            controlnet_conditioning_scale=cn_scale,
            num_inference_steps=28,
            guidance_scale=6.5,
            generator=torch.Generator("cuda").manual_seed(seed),
        ).images[0]
        final_size = tuple(job.get("target_hd_size") or ((1620, 1080) if job["aspect"] == "3:2" else (1440, 1080)))
        res.resize(final_size, Image.Resampling.LANCZOS).save(out_p, quality=95)
        if idx % 10 == 0 or idx == len(jobs):
            print(f"[GPU {gpu_id}] {idx}/{len(jobs)} -> {out_p.name}", flush=True)


if __name__ == "__main__":
    manifest = json.loads((PACK_DIR / "manifest.json").read_text("utf-8"))
    flt = os.environ.get("CLUSTER_FILTER", "all")
    tiers = ("redraw_base",) if flt == "base" else ("redraw_base", "redraw_variant")
    jobs = [x for x in manifest["assets"] if x["redraw_tier"] in tiers]
    if len(sys.argv) == 3 and sys.argv[1] == "--worker":
        gid = int(sys.argv[2])
        worker(gid, jobs[gid::2])
    else:
        p0 = subprocess.Popen([sys.executable, __file__, "--worker", "0"])
        p1 = subprocess.Popen([sys.executable, __file__, "--worker", "1"])
        sys.exit(max(p0.wait(), p1.wait()))
'''
    (pack_dir / "kaggle_batch_redraw.py").write_text(script, encoding="utf-8")


def build_split_zips(out: Path, pack_dir: Path, wanted_rel: list[str], max_mb: float) -> list[Path]:
    """Pack wanted_rel into one monolithic zip (max_mb<=0) or self-contained <max_mb MB zip parts."""
    mono = out / "kaggle_pack_input.zip"
    for stale in out.glob("kaggle_pack_input_part*.zip"):
        stale.unlink(missing_ok=True)
    if max_mb <= 0:
        with zipfile.ZipFile(mono, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for rel in wanted_rel:
                p = pack_dir / rel
                if p.is_file():
                    zf.write(p, rel)
        return [mono]

    mono.unlink(missing_ok=True)
    max_bytes = int(max_mb * 1_000_000)
    parts: list[Path] = []
    idx = 1
    zf: zipfile.ZipFile | None = None
    cur_path: Path | None = None
    cur_count = 0

    for rel in wanted_rel:
        p = pack_dir / rel
        if not p.is_file():
            continue
        fsize = p.stat().st_size
        # Reserve ~128 bytes per entry for ZIP central directory overhead
        if zf is not None and (zf.fp.tell() + fsize + (cur_count + 1) * 128) > max_bytes:
            zf.close()
            parts.append(cur_path)
            zf = None
            idx += 1
        if zf is None:
            cur_path = out / f"kaggle_pack_input_part{idx}.zip"
            zf = zipfile.ZipFile(cur_path, "w", compression=zipfile.ZIP_DEFLATED)
            cur_count = 0
        zf.write(p, rel)
        cur_count += 1

    if zf is not None and cur_path is not None:
        zf.close()
        parts.append(cur_path)
    return parts


def compute_sdxl_and_hd_sizes(w: int, h: int, mode: str) -> tuple[str, list[int], list[int]]:
    """Compute aspect-preserving SDXL generation buckets and final HD output sizes."""
    if mode == "RGBA":
        return "rgba_sprite", [], [w * 4, h * 4]
    if w >= 220 and h <= 168:
        return "3:2", [1216, 832], [1620, 1080]
    if w == 160 and h == 120:
        return "4:3", [1152, 864], [1440, 1080]
    scale = (1620.0 / 240.0) if w >= 220 else (1440.0 / max(w, 160))
    hd_w = max(64, int(round(w * scale / 2) * 2))
    hd_h = max(64, int(round(h * scale / 2) * 2))
    ratio = w / max(h, 1)
    area = 1024 * 1024
    sw = max(512, min(1536, int(round(math.sqrt(area * ratio) / 64)) * 64))
    sh = max(512, min(1536, int(round(math.sqrt(area / ratio) / 64)) * 64))
    return f"{w}x{h}", [sw, sh], [hd_w, hd_h]


# Code-referenced BG/UI/Title/Map/Shop/Gallery/Credits tuples:
# (id, map_off, tile_off, pal_off, layer_kind, transparent_mode, allow_redraw)
# transparent_mode: "auto_green" | "always" | "never"
CODE_BG_SPECS: tuple[tuple[str, int, int, int, str, str, bool], ...] = (
    ("ui_dress_bg", 0x459460, 0x458718, 0x459660, "ui", "auto_green", False),
    ("ui_dress_list", 0x4596a8, 0x4598a0, 0x45a608, "ui", "never", False),
    ("ui_dress_curtain", 0x45ac78, 0x45a650, 0x45addc, "ui", "never", False),
    ("ui_dress_grid", 0x4606ec, 0x45ae04, 0x460d98, "ui", "never", False),
    ("ui_shop_bg", 0x461fc0, 0x461898, 0x462134, "ui", "never", False),
    ("ui_map_overlay", 0x462a2c, 0x462688, 0x462c64, "ui", "never", False),
    ("ui_map_panel", 0x462ce4, 0x462c8c, 0x462df8, "ui", "always", False),
    ("ui_yumi_bg", 0x464b78, 0x464620, 0x464db0, "ui", "never", False),
    ("ui_shop_online", 0x464df8, 0x464fec, 0x465354, "ui", "never", False),
    ("ui_net_catalog", 0x466334, 0x46539c, 0x46693c, "ui", "never", False),
    ("ui_gallery_bg", 0x48070c, 0x48093c, 0x48117c, "ui", "never", False),
    ("ui_portrait_yumi", 0x4811a4, 0x481424, 0x482110, "ui", "always", False),
    ("ui_wardrobe_bg", 0x4a81ac, 0x4a6224, 0x4a89ac, "ui", "never", False),
    ("ui_portrait_chii_dress", 0x4a89d4, 0x4a91d4, 0x4aa87c, "ui", "always", False),
    ("ui_status_bar", 0x4acd20, 0x4aca78, 0x4ad520, "ui", "never", False),
    ("ui_check_frame", 0x4ad5b0, 0x4ad548, 0x4addb0, "ui", "never", False),
    ("ui_white_box", 0x4b2784, 0x4b273c, 0x4b2f84, "ui", "never", False),
    ("ui_shinbo_bg", 0x4b7ad4, 0x4b2fac, 0x4b82d4, "ui", "never", False),
    ("ui_portrait_shinbo", 0x4ba984, 0x4b831c, 0x4bb184, "ui", "always", False),
    ("title_check_card", 0x4befe4, 0x4bf15c, 0x4bf464, "ui", "never", False),
    ("title_stripe_bg", 0x4bfe04, 0x4c0604, 0x4c0aac, "ui", "never", False),
    ("title_sumomo_border", 0x4c0af4, 0x4c12f4, 0x4c1bfc, "ui", "always", False),
    ("op_sumomo_ring", 0x4c1c24, 0x4c2424, 0x4c3b8c, "ui", "always", False),
    ("op_sumomo_title", 0x4c3c34, 0x4c4434, 0x4c5adc, "ui", "always", False),
    ("logo_mmv", 0x4d95fc, 0x4d97a0, 0x4d9e84, "ui", "never", False),
    ("ui_dialog_header", 0x4da0cc, 0x4d9eac, 0x4da294, "ui", "always", False),
    ("map_buildings_strip", 0x4da2fc, 0x4da7d4, 0x4dc44c, "ui", "never", False),
    ("map_town_zoomed", 0x4da4c4, 0x4da7d4, 0x4dc44c, "ui", "never", False),
    ("town_action_map", 0x4dc5a8, 0x4dc8b8, 0x4de66c, "ui", "never", False),
    ("op_flash_frame", 0x4e0ce4, 0x4e0e80, 0x4e1058, "ui", "never", False),
    ("op_lightning", 0x4e10a0, 0x4e1308, 0x4e27f0, "c14", "never", True),
    ("ui_hibiya_frame", 0x6e2dec, 0x6e2c6c, 0x6e2f8c, "ui", "never", False),
    ("ui_portrait_hibiya", 0x6e2fb4, 0x6e3290, 0x6e4130, "ui", "always", False),
    ("end_credits_stage", 0x6ea6c4, 0x6e5b7c, 0x6eaec4, "ui_art", "never", True),
    ("end_credits_cast", 0x6eb06c, 0x6eb86c, 0x6ec594, "ui", "always", False),
    ("end_credits_sky", 0x6f1620, 0x6ecad8, 0x6f1e20, "ui_art", "never", True),
    ("end_staff_01", 0x6f3e7c, 0x6f1f14, 0x6f1e20, "ui", "always", False),
    ("end_staff_02", 0x6f59e4, 0x6f467c, 0x6f1e20, "ui", "always", False),
    ("end_staff_03", 0x6f7ccc, 0x6f61e4, 0x6f1e20, "ui", "always", False),
    ("end_staff_04", 0x6f95f4, 0x6f84cc, 0x6f1e20, "ui", "always", False),
    ("end_staff_05", 0x6fae9c, 0x6f9df4, 0x6f1e20, "ui", "always", False),
    ("end_staff_06", 0x6fcd64, 0x6fb69c, 0x6f1e20, "ui", "always", False),
    ("ui_pastel_grid", 0x6fd5f4, 0x6fd564, 0x6fd75c, "ui", "never", False),
    ("title_clamp_copyright", 0x6fd784, 0x6fd958, 0x6fe318, "ui", "auto_green", False),
    ("title_chobits_logo", 0x6fe340, 0x6fe580, 0x6fefa0, "ui", "never", False),
    ("ui_blue_diamond_bg", 0x6ff7b4, 0x6ff74c, 0x6fffb4, "ui", "never", False),
)

# Code-referenced UI/Button/Portrait/Title/Map/Ending OAM sets + 0x9c9d0 Sumomo/Menu OAMs
CODE_OAM_SPECS: tuple[tuple[str, int, int, int], ...] = (
    ("ui_btn_lr", 0x46129c, 0x460e20, 0x461254),
    ("ui_kao_hideki", 0x461810, 0x4613e8, 0x4617c8),
    ("ui_kao_sumomo", 0x46261c, 0x46215c, 0x4625b4),
    ("ui_cmd_choices", 0x464050, 0x462e68, 0x463fa8),
    ("ui_yumi_icons", 0x466dac, 0x4669a4, 0x466d64),
    ("ui_sound_collection", 0x4852a8, 0x482178, 0x485240),
    ("ui_bgm_se_chibi", 0x4ac8d4, 0x4aa8a4, 0x4ac8ac),
    ("ui_sumomo_walk", 0x4b22a8, 0x4addd8, 0x4b2220),
    ("ui_chibi_thought", 0x4bc27c, 0x4bb1cc, 0x4bc234),
    ("ui_day_chobits_pill", 0x4bdbd4, 0x4bc484, 0x4bdb6c),
    ("map_cursor_ovals", 0x4becac, 0x4be224, 0x4bef7c),
    ("ui_dress_icons", 0x4bfc78, 0x4bf4ac, 0x4bfc50),
    ("ui_pc_hand_icons", 0x4c64d4, 0x4c5ba4, 0x4c64ac),
    ("ui_menu_map_bubble", 0x4deea0, 0x4de7f0, 0x4dee38),
    ("ui_tabs_costume_file", 0x4dfdc8, 0x4df200, 0x4dfd20),
    ("ui_tabs_file_fin", 0x4e0b50, 0x4dff44, 0x4e0aa8),
    ("title_push_start_a", 0x6e4ce8, 0x6e4218, 0x6e4ca0),
    ("title_game_data_btns", 0x6e5874, 0x6e4e40, 0x6e57ac),
    ("end_fin_anim", 0x6eca6c, 0x6ec5bc, 0x6eca44),
    ("title_push_start_b", 0x6ff6cc, 0x6fefe8, 0x6ff684),
    ("menu_sumomo_hoop", 0x4c651c, 0x4c9c34, 0x4c978c),
    ("menu_bg_desk", 0x4c715c, 0x4cd21c, 0x4c9814),
    ("menu_hideki_pc", 0x4c7274, 0x4ce3a4, 0x4c989c),
    ("menu_chii_cards", 0x4c74c0, 0x4cfe0c, 0x4c9924),
    ("menu_sumomo_mini", 0x4c7f18, 0x4d2a74, 0x4c99cc),
    ("menu_sumomo_draw", 0x4c82e4, 0x4d331c, 0x4c9a34),
    ("menu_sumomo_flag", 0x4c848c, 0x4d4264, 0x4c9abc),
    ("menu_sumomo_sleep", 0x4c8e38, 0x4d698c, 0x4c9b44),
    ("menu_sumomo_laptop", 0x4c9048, 0x4d7174, 0x4c9bac),
)

# All 22 minigame character animation sets (0x0149ec..0x015bc0) -> (id, oam_off, tile_off, pal_off)
MINIGAME_OAM_SPECS: tuple[tuple[str, int, int, int], ...] = (
    ("sumomo_idle", 0x469954, 0x468cc4, 0x46990c),
    ("sumomo_bow", 0x46b804, 0x46bce4, 0x46990c),
    ("sumomo_step", 0x46cbec, 0x46d0bc, 0x46990c),
    ("sumomo_turn", 0x46dd04, 0x46e050, 0x46990c),
    ("sumomo_hoop_a", 0x46ee18, 0x46f51c, 0x46990c),
    ("sumomo_hoop_b", 0x470304, 0x470658, 0x46990c),
    ("sumomo_hoop_c", 0x471420, 0x471908, 0x46990c),
    ("sumomo_pom_a", 0x4727f0, 0x472ee4, 0x46990c),
    ("sumomo_pom_b", 0x473bec, 0x473f70, 0x46990c),
    ("sumomo_pom_c", 0x474c18, 0x47514c, 0x46990c),
    ("sumomo_spin", 0x4760f4, 0x47648c, 0x46990c),
    ("hideki_idle", 0x46ab04, 0x469e34, 0x46aabc),
    ("hideki_bow", 0x476e14, 0x47728c, 0x46aabc),
    ("hideki_wave_a", 0x477c14, 0x477e90, 0x46aabc),
    ("hideki_wave_b", 0x478b18, 0x478d94, 0x46aabc),
    ("hideki_turn", 0x479a1c, 0x479c4c, 0x46aabc),
    ("hideki_hoop_a", 0x47a8b4, 0x47add8, 0x46aabc),
    ("hideki_hoop_b", 0x47ba00, 0x47bc84, 0x46aabc),
    ("hideki_hoop_c", 0x47c78c, 0x47cb3c, 0x46aabc),
    ("hideki_pom_a", 0x47d804, 0x47dccc, 0x46aabc),
    ("hideki_pom_b", 0x47e814, 0x47eae0, 0x46aabc),
    ("hideki_pom_c", 0x47f648, 0x47fa44, 0x46aabc),
    ("mg_icon", 0x46b520, 0x46af70, 0x46b4f8),
)

# Opening Chii Eye Awakening (Stage 1: OAM on BG; Stage 2: OAM behind keyhole BG)
EYE_WAKE_STAGES = (
    (
        "s1",
        (0x4e29b0, 0x4e2c60, 0x4e5358),
        False,
        (
            (0x4ea254, 0x4e5400, 0x4ea108),
            (0x4ef1a0, 0x4ea498, 0x4ea30c),
            (0x4f40f4, 0x4ef3ec, 0x4ef258),
            (0x4f904c, 0x4f4344, 0x4f41ac),
            (0x4fdfc0, 0x4f92b8, 0x4f9104),
            (0x502f38, 0x4fe230, 0x4fe078),
        ),
    ),
    (
        "s2",
        (0x502ff0, 0x5032e4, 0x505ac8),
        True,
        (
            (0x50ad08, 0x505d00, 0x505b78),
            (0x50ff40, 0x50af38, 0x50ad8c),
            (0x515194, 0x51018c, 0x50ffc4),
            (0x519000, 0x5153f8, 0x515218),
            (0x51ce58, 0x519250, 0x519068),
        ),
    ),
)


def is_green_chroma(pcols: list[tuple[int, int, int]]) -> bool:
    return bool(pcols) and pcols[0][1] >= 200 and pcols[0][0] <= 40 and pcols[0][2] <= 40


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT)
    ap.add_argument("--waifu2x", type=Path, default=WAIFU2X_DEFAULT)
    ap.add_argument("--no-waifu2x", action="store_true")
    ap.add_argument("--zip", action="store_true")
    ap.add_argument("--split-mb", type=float, default=0.0, help="Split zip into independent parts <= N MB (e.g. 22)")
    args = ap.parse_args()

    rom = ROM_PATH.read_bytes()
    out = args.out
    raw_dir = out / "raw_1x"
    pack_dir = out / "kaggle_pack"
    sheets_dir = out / "contact_sheets"
    prev_sha: dict[str, str] = {}
    prev_manifest = pack_dir / "manifest.json"
    if prev_manifest.is_file():
        try:
            for prev_a in json.loads(prev_manifest.read_text("utf-8")).get("assets", []):
                if prev_a.get("waifu4x_rel") and prev_a.get("pixel_sha1"):
                    prev_sha[prev_a["waifu4x_rel"]] = prev_a["pixel_sha1"]
        except Exception:
            prev_sha = {}

    if out.exists():
        shutil.rmtree(raw_dir, ignore_errors=True)
        shutil.rmtree(sheets_dir, ignore_errors=True)
        shutil.rmtree(out / "_inspect", ignore_errors=True)
    raw_dir.mkdir(parents=True, exist_ok=True)
    pack_dir.mkdir(parents=True, exist_ok=True)

    assets: list[dict] = []
    seen_sha: dict[str, str] = {}
    used_ids: set[tuple[str, str]] = set()

    def register_img(
        img: Image.Image,
        cat: str,
        aid: str,
        note: str = "",
        redraw: bool = True,
        waifu_sprite: bool = False,
        extra: dict | None = None,
    ) -> None:
        base_aid = aid
        suffix = 2
        while (cat, aid) in used_ids:
            aid = f"{base_aid}_v{suffix}"
            suffix += 1
        used_ids.add((cat, aid))

        rel = f"{cat}/{aid}.png"
        dst = raw_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        img.save(dst)
        h = hashlib.sha1(dst.read_bytes()).hexdigest()[:12]
        dup_of = seen_sha.get(h)
        if dup_of is None:
            seen_sha[h] = aid
        w, hh = img.size
        aspect, sdxl_sz, hd_sz = compute_sdxl_and_hd_sizes(w, hh, img.mode)
        rec = {
            "id": aid,
            "category": cat,
            "size": [w, hh],
            "aspect": aspect,
            "sdxl_size": sdxl_sz,
            "target_hd_size": hd_sz,
            "pixel_sha1": h,
            "exact_duplicate_of": dup_of,
            "raw_rel": rel,
            "waifu4x_rel": f"input_4x/{rel}" if (redraw or waifu_sprite) and dup_of is None else "",
            "redraw_rel": f"{cat}/{aid}.png",
            "needs_redraw": redraw and (dup_of is None),
            "waifu_sprite": waifu_sprite and (dup_of is None),
            "note": note,
        }
        if extra:
            rec.update(extra)
        assets.append(rec)

    def ptr_at(off: int) -> int:
        v = struct.unpack_from("<I", rom, off)[0]
        if not (0x08000000 <= v < 0x08000000 + len(rom)):
            raise ValueError(f"Invalid ROM ptr at {off:#x}: {v:#x}")
        return v - 0x08000000

    # 1. 0x9123c: Scene Backgrounds (4bpp, including 240x256 prolog01)
    print("1/9 Extracting 0x9123c Scene Backgrounds...")
    for off in range(0x9123c, 0x9143c, 16):
        m, t, p, c = struct.unpack_from("<4I", rom, off)
        if not m:
            continue
        nm = read_ascii(rom, c).removesuffix("_asc")
        img = render_bg_tilemap(load_blob(rom, m), load_blob(rom, t), decode_palette(rom, p))
        register_img(img, "01_bg", nm, note="scene_bg_4bpp", redraw=(nm != "bb"))

    # 2. 0x9143c: Event CGs, Prologue, Endings (8bpp, full tall heights preserved)
    print("2/9 Extracting 0x9143c Event CGs, Prologue & 10 Endings...")
    seen_tuples = set()
    for idx in range(192):
        m, t, p, c = struct.unpack_from("<4I", rom, 0x9143c + idx * 16)
        nm = read_ascii(rom, c).removesuffix("_asc")
        if nm == "dammy" and (m, t, p) in seen_tuples:
            continue
        seen_tuples.add((m, t, p))
        img = render_bg_tilemap(load_blob(rom, m), load_blob(rom, t), decode_palette(rom, p))
        if nm.startswith("end"):
            cat = "02_end"
        elif nm.startswith("pro_"):
            cat = "02_prologue"
        else:
            cat = "02_cg"
        register_img(img, cat, f"{idx:03d}_{nm}", note="event_cg_8bpp", redraw=(nm != "dammy"))

    # 3. UI Screens, Dialog Boxes, Title, Town Map, Wardrobe, Shop, Gallery, Save/History & Credits
    print("3/9 Extracting UI Screens, Title, Map, Shop, Save/History, Credits & OAM Icons...")
    seen_ui: set[tuple[int, int, int]] = set()
    for off in range(0x9103c, 0x9123c, 16):
        m, t, p, c = struct.unpack_from("<4I", rom, off)
        if not m or not t or not p:
            continue
        nm = read_ascii(rom, c).removesuffix("_asc")
        if nm == "NULL" or (m, t, p) in seen_ui:
            continue
        seen_ui.add((m, t, p))
        pc = decode_palette(rom, p)
        trans = is_green_chroma(pc) or nm.startswith(("wall01_win", "history3", "save_file", "d_01"))
        img = render_bg_tilemap(load_blob(rom, m), load_blob(rom, t), pc, transparent_bg0=trans)
        cat = "01_ui_rgba" if img.mode == "RGBA" else "01_ui_screens"
        register_img(img, cat, nm, note="ui_table_0x9103c", redraw=False, waifu_sprite=True)

    for uid, m, t, p, lkind, tmode, allow_redraw in CODE_BG_SPECS:
        pc = decode_palette(rom, p)
        trans = (tmode == "always") or (tmode == "auto_green" and is_green_chroma(pc))
        if uid == "town_action_map":
            # town_action_map loads its 8bpp palette at BG palette index 16 and composites upper-row buildings from OAM 0x4e0b50 frame 5.
            pal_shifted = [(0, 0, 0)] * 16 + pc
            bg_img = render_bg_tilemap(load_blob(rom, m), load_blob(rom, t), pal_shifted, transparent_bg0=trans).convert("RGBA")
            top_oam = load_blob(rom, 0x4E0B50)
            top_tiles = load_blob(rom, 0x4DFF44)
            top_pal = decode_palette(rom, 0x4E0AA8)
            composite_oam_frame(bg_img, top_oam, top_tiles, top_pal, frame_idx=5, ox=80, oy=16)
            img = bg_img.convert("RGB")
        else:
            img = render_bg_tilemap(load_blob(rom, m), load_blob(rom, t), pc, transparent_bg0=trans)
        if lkind == "c14":
            register_img(img, "03_c14", uid, note="op_cutin", redraw=True)
        elif img.mode == "RGBA":
            register_img(img, "01_ui_rgba", uid, note="code_ui_rgba", redraw=False, waifu_sprite=True)
        else:
            register_img(img, "01_ui_screens", uid, note="code_ui_bg" if not allow_redraw else "credits_art", redraw=allow_redraw, waifu_sprite=True)

    seen_aob: set[tuple[int, int, int]] = set()
    for off in range(0x922ec, 0x9256c, 20):
        o, t, p, s, _ = struct.unpack_from("<5I", rom, off)
        if not o or not t or not p:
            continue
        nm = read_ascii(rom, s).removesuffix("_aob")
        if nm == "NULL" or (o, t, p) in seen_aob:
            continue
        seen_aob.add((o, t, p))
        oam, tb, pc = load_blob(rom, o), load_blob(rom, t), decode_palette(rom, p)
        nf = struct.unpack_from("<H", oam, 4)[0]
        for fi in range(nf):
            im = render_oam_frame(oam, tb, pc, fi)
            if im is not None:
                register_img(im, "01_ui_rgba", f"{nm}_f{fi:02d}", note="ui_aob_0x922ec", redraw=False, waifu_sprite=True)

    for oid, o, t, p in CODE_OAM_SPECS:
        oam, tb, pc = load_blob(rom, o), load_blob(rom, t), decode_palette(rom, p)
        nf = struct.unpack_from("<H", oam, 4)[0]
        for fi in range(nf):
            im = render_oam_frame(oam, tb, pc, fi)
            if im is not None:
                register_img(im, "01_ui_rgba", f"{oid}_f{fi:02d}", note="code_ui_oam", redraw=False, waifu_sprite=True)

    # 4. C14 + g7 + g15 + g8/g6a/g6b + Awakening Eye Sequence
    print("4/9 Extracting C14, g7, g15, g8, g6a, g6b & Eye Awakening Sequences...")
    p = 0x524e7c
    c14_idx = 0
    while p < 0x5e562b:
        if rom[p] == 0x10:
            res = lz77(rom, p)
            if res is not None and res[0][:4] == b"\x02\x00\x00\x00":
                mb = res[0]
                p2 = (res[1] + 3) & ~3
                res2 = lz77(rom, p2)
                if res2 is not None and res2[0][:4] == b"\x01\x00\x00\x00":
                    tb = res2[0]
                    p3 = (res2[1] + 3) & ~3
                    if rom[p3:p3 + 4] == b"\x03\x00\x00\x00":
                        img = render_bg_tilemap(mb, tb, decode_palette(rom, p3), fixed_cutin_box=True)
                        register_img(img, "03_c14", f"c14_{c14_idx:02d}", note=f"@{p:#x}", redraw=True)
                        c14_idx += 1
                        cnt = struct.unpack_from("<I", rom, p3 + 4)[0]
                        p = (p3 + 8 + cnt * 2 + 3) & ~3
                        continue
        p += 4

    for seq_name, n_frames, t_base, m_base, p_base, note_lbl in (
        ("g7_hideki", 7, 0x9e0bc, 0x9e0f4, 0x9e0d8, "anim_cutin_7f"),
        ("g15_chii", 15, 0x9e2d8, 0x9e314, 0x9e350, "anim_cutin_15f"),
        ("g8_chii_iris", 8, 0x9dd1c, 0x9dd3c, 0x9dd5c, "anim_cutin_8f"),
        ("g6a_chii_turn", 6, 0x9dd7c, 0x9dd94, 0x9ddac, "anim_cutin_6f"),
        ("g6b_hideki_turn", 6, 0x9ddc4, 0x9dddc, 0x9ddf4, "anim_cutin_6f"),
    ):
        for i in range(n_frames):
            im = render_bg_tilemap(
                load_blob(rom, ptr_at(m_base + i * 4)),
                load_blob(rom, ptr_at(t_base + i * 4)),
                decode_palette(rom, ptr_at(p_base + i * 4)),
                fixed_cutin_box=True,
            )
            register_img(im, "03_c14_anim", f"{seq_name}_{i:02d}", note=note_lbl, redraw=True)

    for st_id, (bm, bt, bp), behind_bg, oam_list in EYE_WAKE_STAGES:
        bg_im = render_bg_tilemap(
            load_blob(rom, bm), load_blob(rom, bt), decode_palette(rom, bp),
            fixed_cutin_box=True, transparent_bg0=behind_bg,
        ).convert("RGBA")
        seq_idx = 0
        for oo, ot, op in oam_list:
            oam, tb, pc = load_blob(rom, oo), load_blob(rom, ot), decode_palette(rom, op)
            nf = struct.unpack_from("<H", oam, 4)[0]
            for fi in range(nf):
                o_canv = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
                composite_oam_frame(o_canv, oam, tb, pc, fi, ox=32, oy=8)
                if behind_bg:
                    comp = Image.new("RGBA", (160, 120), (0, 0, 0, 255))
                    comp.alpha_composite(o_canv.crop((0, 0, 160, 120)))
                    comp.alpha_composite(bg_im)
                else:
                    comp = bg_im.copy()
                    comp.alpha_composite(o_canv.crop((0, 0, 160, 120)))
                register_img(comp.convert("RGB"), "03_c14_anim", f"eye_wake_{st_id}_{seq_idx:02d}", note="eye_wake_seq", redraw=True)
                seq_idx += 1

    # 5. 0x9256c..0x929a4: 18 Chii Standing Outfits + aligned base expressions
    print("5/9 Extracting 18 Chii Standing Bust-Up Outfits & Aligned Expressions...")
    seen_bases: set[str] = set()
    for idx, off in enumerate(range(0x9256c, 0x929a4, 60)):
        o1, t1, p1, s1, _ = struct.unpack_from("<5I", rom, off)
        o3, t3, p3, s3, _ = struct.unpack_from("<5I", rom, off + 40)
        bname = read_ascii(rom, s1).removesuffix("_aob")
        oname = read_ascii(rom, s3).removesuffix("_aob")
        boam, btb, bpal = load_blob(rom, o1), load_blob(rom, t1), decode_palette(rom, p1)
        nf = struct.unpack_from("<H", boam, 4)[0]
        canv = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        composite_oam_frame(canv, boam, btb, bpal, nf - 1)
        composite_oam_frame(canv, load_blob(rom, o3), load_blob(rom, t3), decode_palette(rom, p3), 0)
        bb = canv.getbbox()
        if bb:
            register_img(
                canv.crop(bb),
                "04_chii_bust_rgba",
                f"{idx:02d}_{oname}_{bname}",
                note=f"bust_outfit:{bname}",
                redraw=False,
                waifu_sprite=True,
                extra={"bust_base": bname, "canvas_bbox": list(bb)},
            )
        if bname not in seen_bases:
            seen_bases.add(bname)
            for fi in range(nf):
                res = render_oam_frame_with_bbox(boam, btb, bpal, fi)
                if res is not None:
                    im, ebb = res
                    register_img(
                        im,
                        "04_chii_bust_parts_rgba",
                        f"{bname}_f{fi:02d}",
                        note="bust_part",
                        redraw=False,
                        waifu_sprite=True,
                        extra={"bust_base": bname, "frame_idx": fi, "canvas_bbox": list(ebb)},
                    )

    # 6. 0x9e110: Chii 19 Closeup Lip/Blink OAM Frames
    print("6/9 Extracting 19 Chii Closeup Frames (0x9e110)...")
    for i in range(19):
        im = render_oam_frame(
            load_blob(rom, ptr_at(0x9e15c + i * 4)),
            load_blob(rom, ptr_at(0x9e110 + i * 4)),
            decode_palette(rom, ptr_at(0x9e1a8 + i * 4)),
            0,
        )
        if im is not None:
            register_img(im, "04_chii_closeup_rgba", f"chii_closeup_{i:02d}", note="oam_8bpp_rgba", redraw=False, waifu_sprite=True)

    # 7. 0x9de0c + 0x9df64: OP Hands Animation + 0x523fc0 Title Pill Zoom
    print("7/9 Extracting OP Hands Animation & Chobits Pill Zoom...")
    for i in range(28):
        bg_im = render_bg_tilemap(
            load_blob(rom, ptr_at(0x9de80 + i * 4)),
            load_blob(rom, ptr_at(0x9de0c + i * 4)),
            decode_palette(rom, ptr_at(0x9def4 + i * 4)),
            fixed_cutin_box=True,
        )
        register_img(bg_im, "04_op_hands_anim_bg", f"op_bg_{i:02d}", note="silhouette_4bpp_bg", redraw=False)
        fg_im = render_oam_frame(
            load_blob(rom, ptr_at(0x9dfd8 + i * 4)),
            load_blob(rom, ptr_at(0x9df64 + i * 4)),
            decode_palette(rom, ptr_at(0x9e04c + i * 4)),
            0,
        )
        if fg_im is not None:
            register_img(fg_im, "04_op_hands_anim_rgba", f"op_hands_{i:02d}", note="oam_8bpp_rgba", redraw=False, waifu_sprite=True)

    pill_oam, pill_tb, pill_pc = load_blob(rom, 0x523fc0), load_blob(rom, 0x51d69c), decode_palette(rom, 0x523e24)
    for fi in range(struct.unpack_from("<H", pill_oam, 4)[0]):
        im = render_oam_frame(pill_oam, pill_tb, pill_pc, fi)
        if im is not None:
            register_img(im, "01_ui_rgba", f"op_chobits_pill_{fi:02d}", note="op_title_zoom", redraw=False, waifu_sprite=True)

    # 8. 0x92a68: 18 Character KAO portraits (74 frames)
    print("8/9 Extracting 18 Character KAO Portraits (74 frames)...")
    koff = 0x92a68
    while True:
        _flag, o_addr, t_addr, p_addr, l_addr = struct.unpack_from("<5I", rom, koff)
        if o_addr == 0:
            break
        nm = read_ascii(rom, l_addr)
        oam, tb, pcols = load_blob(rom, o_addr), load_blob(rom, t_addr), decode_palette(rom, p_addr)
        n_frames = struct.unpack_from("<H", oam, 4)[0]
        for fi in range(n_frames):
            im = render_oam_frame(oam, tb, pcols, fi)
            if im is not None:
                register_img(im, "05_kao_rgba", f"{nm}_f{fi:02d}", note=f"{nm} frame {fi}", redraw=False, waifu_sprite=True)
        koff += 20

    # 9. Minigame frame + ALL 22 Sumomo/Hideki animations + HUD icons
    print("9/9 Extracting Full Minigame Sprites (22 anims + HUD)...")
    mg_bg = render_bg_tilemap(
        load_blob(rom, ptr_at(0x1270c)),
        load_blob(rom, ptr_at(0x12710)),
        decode_palette(rom, ptr_at(0x12714)),
    )
    register_img(mg_bg, "06_minigame_rgba", "mg_frame_bg", note="minigame_bg_4bpp", redraw=False, waifu_sprite=True)
    for m_name, oo, to, po in MINIGAME_OAM_SPECS:
        oam, tb, pcols = load_blob(rom, oo), load_blob(rom, to), decode_palette(rom, po)
        nf = struct.unpack_from("<H", oam, 4)[0]
        for fi in range(nf):
            im = render_oam_frame(oam, tb, pcols, fi)
            if im is not None:
                register_img(im, "06_minigame_rgba", f"{m_name}_{fi:02d}", note=f"minigame_{m_name}", redraw=False, waifu_sprite=True)

    # Visual similarity clustering on redrawable categories
    print("Clustering visual similarities across redrawable categories...")
    cid = 0
    cluster_stats = {}
    prompt_by_cat = {
        "01_bg": (
            "2000s CLAMP Chobits anime visual novel background scenery, crisp hand-painted anime background art, "
            "clean architectural linework, atmospheric lighting, no characters, no text"
        ),
        "01_ui_screens": (
            "2000s CLAMP Chobits anime illustration backdrop, crisp hand-painted 2002 Madhouse anime lighting, "
            "clean atmospheric colors, strictly preserve layout and framing, no text"
        ),
        "02_cg": (
            "2000s CLAMP Chobits anime visual novel event CG illustration, Chii and Hideki in Madhouse 2002 TV anime cel style, "
            "clean anime lineart, rich soft cel shading, strictly preserve pose, framing, and colors"
        ),
        "02_prologue": (
            "2000s CLAMP Chobits anime visual novel prologue scene, atmospheric anime cel illustration, "
            "clean lineart, strictly preserve composition and palette"
        ),
        "02_end": (
            "2000s CLAMP Chobits anime visual novel ending CG illustration, Madhouse 2002 anime style, "
            "clean lineart, luminous anime shading, strictly preserve character pose and composition"
        ),
        "03_c14": (
            "2000s CLAMP Chobits anime opening and cut-in scene, crisp 2002 TV anime cel style, "
            "clean thin lineart, preserve framing and character features strictly"
        ),
        "03_c14_anim": (
            "2000s CLAMP Chobits anime close-up animation frame, crisp 2002 TV anime cel style, "
            "clean lineart, preserve exact expression, eye openness, and finger positions for frame consistency"
        ),
    }
    denoise_by_cat = {"01_bg": 0.45, "01_ui_screens": 0.42, "02_end": 0.45, "03_c14_anim": 0.30}
    redraw_cats = ("01_bg", "01_ui_screens", "02_cg", "02_prologue", "02_end", "03_c14", "03_c14_anim")
    for cat in redraw_cats:
        sub = [a for a in assets if a["category"] == cat and a["needs_redraw"]]
        clusters = cluster_images(sub, raw_dir)
        cluster_stats[cat] = {"unique_images": len(sub), "base_clusters": len(clusters)}
        for grp in clusters:
            cid += 1
            for k, item in enumerate(grp):
                item["cluster_id"] = cid
                item["is_cluster_rep"] = (k == 0)
                item["redraw_tier"] = "redraw_base" if k == 0 else "redraw_variant"
                item["recommended_denoise"] = denoise_by_cat.get(cat, 0.38)
                item["prompt_hint"] = prompt_by_cat[cat]

    for a in assets:
        a.setdefault("cluster_id", 0)
        a.setdefault("is_cluster_rep", False)
        if not a["needs_redraw"]:
            if a.get("waifu_sprite"):
                a["redraw_tier"] = "waifu4x_rgba_sprite"
            elif a["note"].startswith("scene_bg") or a["note"].startswith("event_cg"):
                a["redraw_tier"] = "placeholder_or_dup_skip"
            else:
                a["redraw_tier"] = "pixel_or_dup_skip"
            a["recommended_denoise"] = 0.0
            a["prompt_hint"] = ""

    # Contact sheets
    print("Rendering contact sheets...")
    sheets = []
    sheet_cats = (
        "01_bg", "01_ui_screens", "01_ui_rgba", "02_cg", "02_prologue", "02_end",
        "03_c14", "03_c14_anim", "04_chii_bust_rgba", "04_chii_bust_parts_rgba",
        "04_chii_closeup_rgba", "04_op_hands_anim_rgba", "05_kao_rgba", "06_minigame_rgba",
    )
    for cat in sheet_cats:
        sub = [a for a in assets if a["category"] == cat]
        if sub:
            sheets.extend(make_contact_sheets(sub, raw_dir, sheets_dir, f"sheet_{cat}"))

    # Run waifu2x anime 4x preprocessing (reusing cached 4x PNGs when raw pixel_sha1 is unchanged)
    waifu_items = [a for a in assets if a["waifu4x_rel"]]
    redraw_items = [a for a in assets if a["redraw_tier"] in ("redraw_base", "redraw_variant")]
    wanted_4x = {pack_dir / a["waifu4x_rel"] for a in waifu_items}
    in4x_dir = pack_dir / "input_4x"
    if in4x_dir.exists():
        for existing in in4x_dir.rglob("*"):
            if existing.is_file() and existing not in wanted_4x:
                existing.unlink(missing_ok=True)
    for a in waifu_items:
        dst_4x = pack_dir / a["waifu4x_rel"]
        if dst_4x.exists() and prev_sha.get(a["waifu4x_rel"]) != a["pixel_sha1"]:
            dst_4x.unlink(missing_ok=True)
    if not args.no_waifu2x:
        if not args.waifu2x.exists():
            raise SystemExit(f"waifu2x not found: {args.waifu2x}")
        pending_4x = [(raw_dir / a["raw_rel"], pack_dir / a["waifu4x_rel"]) for a in waifu_items if not (pack_dir / a["waifu4x_rel"]).exists()]
        print(f"Running waifu2x upconv_7_anime 4x on {len(pending_4x)}/{len(waifu_items)} assets ({len(redraw_items)} redraw + sprites/UI)...")
        run_waifu2x_batch(args.waifu2x, pending_4x)

    summary = {
        "total_extracted": len(assets),
        "redraw_unique_images": len(redraw_items),
        "redraw_base_clusters": sum(v["base_clusters"] for v in cluster_stats.values()),
        "by_category": cluster_stats,
        "waifu4x_total_inputs": len(waifu_items),
        "ui_screens": sum(1 for a in assets if a["category"] == "01_ui_screens"),
        "ui_rgba": sum(1 for a in assets if a["category"] == "01_ui_rgba"),
        "sprites_chii_bust_outfits": sum(1 for a in assets if a["category"] == "04_chii_bust_rgba"),
        "sprites_chii_bust_parts": sum(1 for a in assets if a["category"] == "04_chii_bust_parts_rgba"),
        "sprites_chii_closeup": sum(1 for a in assets if a["category"] == "04_chii_closeup_rgba"),
        "sprites_op_hands": sum(1 for a in assets if a["category"] == "04_op_hands_anim_rgba"),
        "sprites_kao_frames": sum(1 for a in assets if a["category"] == "05_kao_rgba"),
        "sprites_minigame": sum(1 for a in assets if a["category"] == "06_minigame_rgba"),
        "contact_sheets": sheets,
    }
    manifest = {"summary": summary, "assets": assets}
    (pack_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    (out / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    write_kaggle_template(pack_dir)

    if args.zip or args.split_mb > 0:
        ordered_rel = ["manifest.json", "kaggle_batch_redraw.py"] + sorted(a["waifu4x_rel"] for a in waifu_items)
        zpaths = build_split_zips(out, pack_dir, ordered_rel, args.split_mb)
        for zp in zpaths:
            mb = zp.stat().st_size / (1000 * 1000)
            mib = zp.stat().st_size / (1024 * 1024)
            print(f"Zipped -> {zp} ({mb:.2f} MB / {mib:.2f} MiB)")

    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
