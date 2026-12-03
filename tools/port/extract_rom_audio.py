#!/usr/bin/env python3
"""用原版 ROM 的声音鉴赏 + BizHawk 数字直采 BGM / SE / VOICE。

为什么不是直接切 ROM：
  GBA 的 BGM 不是 WAV/OGG 文件，而是由声音驱动实时合成的音序 + 采样。
  原始 ROM 里能切出来的是样本和序列，不是可直接播放的成品曲目。
  这里用游戏自己的声音鉴赏菜单播放，再从模拟器数字输出采集 WAV，
  可重复、无需真机、无需麦克风，也不会混入桌面通知等环境声。

前置：
  - 原版 ROM：0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba
  - 已通关存档对应的声音鉴赏状态：local/full-qa/extra-native-sound.state
  - emulator/bizhawk/EmuHawk.exe 与 ffmpeg

用法：
    python -B tools/port/extract_rom_audio.py --only bgm --max 1
    python -B tools/port/extract_rom_audio.py --only bgm
    python -B tools/port/extract_rom_audio.py --only se --only voice
    python -B tools/port/extract_rom_audio.py  # 默认 bgm + se + voice

产物：
  port/audio/bgm/<manifest name>.ogg
  port/audio/se/<manifest name>.ogg
  port/audio/voice/<manifest name>.ogg
  local/analysis/rom_audio/report.json（来源、时长、响度、告警）
"""
from __future__ import annotations

import argparse
import array
import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import sys
import time
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
STATE = ROOT / "local" / "full-qa" / "extra-native-sound.state"
BIZHAWK = ROOT / "emulator" / "bizhawk" / "EmuHawk.exe"
MANIFEST = ROOT / "port" / "data" / "audio_manifest.json"
AUDIO_ROOT = ROOT / "port" / "audio"
WORK = ROOT / "local" / "analysis" / "rom_audio"
FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
FFPROBE = shutil.which("ffprobe") or "ffprobe"

# Reference BGM lengths in seconds. The recording itself is produced by this
# game's own sound engine from the user's ROM, not copied from an external rip.
BGM_SECONDS = [
    193, 125, 80, 126, 155, 88, 56, 124, 189, 178,
    86, 118, 192, 94, 138, 107, 222, 7, 5,
]
SE_INITIAL_SECONDS = 20.0
SE_LONG_SECONDS = 300.0
VOICE_SECONDS = 10.0
LOOP_MIN_SECONDS = 0.2
LOOP_MAX_SECONDS = 8.0
LOOP_CORR_MIN = 0.995
FPS = 59.7275
NAV_TAP_FRAMES = 25  # 5 held + 20 released, matching the Lua helper.
START_FRAMES = 30


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_manifest() -> dict:
    payload = json.loads(MANIFEST.read_text(encoding="utf-8"))
    for kind in ("bgm", "se", "voice"):
        if not isinstance(payload.get(kind), list):
            raise SystemExit(f"manifest 缺少 {kind} 列表：{MANIFEST}")
    payload["bgm"].sort(key=lambda row: int(row.get("track", row["name"][1:3])))
    payload["se"].sort(key=lambda row: int(row["name"][1:3]))
    payload["voice"].sort(key=lambda row: (int(row["name"][1:3]), row["name"]))
    expected = {"bgm": 19, "se": 24, "voice": 20}
    for kind, count in expected.items():
        if len(payload[kind]) != count:
            raise SystemExit(f"manifest {kind}={len(payload[kind])}，期望 {count}")
    return payload


def lua_capture(kind: str, index: int, seconds: float) -> tuple[str, int, int]:
    nav = 0
    lines = [
        "client.SetSoundOn(true)",
        "client.speedmode(6400)",
        "local function adv(n) for i = 1, n do emu.frameadvance() end end",
        "local function tap(k, n)",
        "  for i = 1, n do joypad.set({[k] = true}); emu.frameadvance() end",
        "  joypad.set({}); adv(20)",
        "end",
        "local function press(k, n)",
        "  for i = 1, n do joypad.set({[k] = true}); emu.frameadvance() end",
        "  joypad.set({})",
        "end",
        f"adv({START_FRAMES})",
    ]
    if kind in ("se", "voice"):
        downs = 1 if kind == "se" else 2
        lines.append(f'tap("Down", 5) -- {"SE" if kind == "se" else "VOICE"} 行')
        if downs == 2:
            lines.append('tap("Down", 5)')
        nav += downs
    for _ in range(index):
        lines.append('tap("Right", 5)')
        nav += 1
    # 开始播放的位置。BizHawk 的 pause_av 在逐帧脚本里并不可靠地把导航段排除，
    # 因此不依赖它：整段录制后用 play_frame 精确裁掉菜单导航/光标音。
    play_frame = START_FRAMES + nav * NAV_TAP_FRAMES + 2
    lines += [
        'press("A", 2) -- 开始播放；不要等 20 帧，否则会丢掉开头',
    ]
    capture_frames = max(1, round(seconds * FPS))
    # 不要在结尾 pause_av：BizHawk 的 WAV writer 在 pause 状态下退出时不会回填
    # RIFF/data 长度。让脚本自然结束，由 --dump-close 在总帧数处关闭并写完整头。
    lines += ["adv(%d)" % capture_frames]
    total = play_frame + capture_frames + 8
    return "\n".join(lines) + "\n", total, play_frame


def run_bizhawk(kind: str, row: dict, index: int, seconds: float, raw: Path) -> float:
    lua, total, play_frame = lua_capture(kind, index, seconds)
    lua_path = raw.with_suffix(".lua")
    lua_path.write_text(lua, encoding="utf-8")
    log_path = raw.with_suffix(".bizhawk.log")
    args = [
        str(BIZHAWK),
        "--load-state", str(STATE),
        f"--lua={lua_path}",
        "--dump-type", "wave",
        "--audiosync", "false",
        "--dump-name", str(raw),
        "--dump-length", str(total + 8),
        "--dump-close",
        str(ROM),
    ]
    started = time.monotonic()
    timeout = max(120, int(seconds / 8) + 60)
    with log_path.open("w", encoding="utf-8") as log:
        proc = subprocess.run(args, cwd=str(ROOT), stdout=log, stderr=subprocess.STDOUT,
                              text=True, timeout=timeout)
    if proc.returncode != 0:
        raise RuntimeError(f"BizHawk 退出码 {proc.returncode}，日志 {log_path}")
    if not raw.exists() or raw.stat().st_size < 1000:
        raise RuntimeError(f"没有生成有效 WAV：{raw}")
    print(f"  captured {row['name']} in {time.monotonic() - started:.1f}s -> {raw.stat().st_size / 1e6:.1f} MB")
    return play_frame / FPS


def capture_ended(stats: dict, capture_seconds: float) -> bool:
    """True when the tail of the capture is real silence, not the clip boundary."""
    return stats["last"] < stats["duration"] - 0.5 and stats["last"] < capture_seconds - 0.5


def detect_loop_period(raw: Path, play_start: float) -> float:
    """Find an exactly repeating SE loop after the one-second attack.

    Long ambient SEs (S18/S19/S20) are not periodic and naturally end near 159s;
    S30_MMV is a short periodic loop that does not end. Requiring the same period at
    P and 2P avoids marking ordinary repeated notes/footsteps as loops.
    """
    params, samples = read_pcm(raw)
    if params.nframes == 0:
        return 0.0
    channels = params.nchannels
    rate = params.framerate
    start = int((play_start + 2.0) * rate)
    end = min(params.nframes, start + int(6.0 * rate))
    if end - start < int(2.0 * rate):
        return 0.0
    # 2205 Hz is enough to verify a sub-8s loop and keeps pure-Python analysis small.
    stride = 20
    mono: list[float] = []
    for frame in range(start, end, stride):
        base = frame * channels
        mono.append(sum(float(samples[base + ch]) for ch in range(channels)) / channels)
    count = len(mono)
    mono_mean = sum(mono) / count
    mono = [value - mono_mean for value in mono]
    ac_rms = math.sqrt(sum(value * value for value in mono) / count)
    if ac_rms < 100.0:
        return 0.0  # DC-only tail: there is no audible waveform to loop
    sample_rate = rate / stride
    best = 0.0
    for tenth_ms in range(int(LOOP_MIN_SECONDS * 100), int(LOOP_MAX_SECONDS * 100) + 1):
        period = tenth_ms / 100.0
        lag = int(round(period * sample_rate))
        if lag <= 0 or lag * 3 >= count:
            continue
        n = count - lag
        xy = sum(mono[i] * mono[i + lag] for i in range(n))
        xx = sum(mono[i] * mono[i] for i in range(n))
        yy = sum(mono[i + lag] * mono[i + lag] for i in range(n))
        corr = xy / math.sqrt(max(xx * yy, 1e-12))
        if corr < LOOP_CORR_MIN or best and period >= best:
            continue
        # Verify against the next period too; a one-off repeated phrase fails this.
        lag2 = lag * 2
        n2 = count - lag2
        xy2 = sum(mono[i] * mono[i + lag2] for i in range(n2))
        xx2 = sum(mono[i] * mono[i] for i in range(n2))
        yy2 = sum(mono[i + lag2] * mono[i + lag2] for i in range(n2))
        corr2 = xy2 / math.sqrt(max(xx2 * yy2, 1e-12))
        if corr2 >= LOOP_CORR_MIN:
            best = period
    return best


def read_pcm(path: Path) -> tuple[wave._wave_params, array.array]:
    with wave.open(str(path), "rb") as wav:
        params = wav.getparams()
        if params.sampwidth != 2 or params.nchannels not in (1, 2):
            raise RuntimeError(f"不支持的 WAV 格式：{params}")
        data = wav.readframes(params.nframes)
    samples = array.array("h")
    samples.frombytes(data)
    if sys.byteorder != "little":
        samples.byteswap()
    return params, samples


def pcm_stats(path: Path, after: float = 0.0) -> dict:
    """Measure audio only, after removing the capture's constant DC offset.

    BizHawk can leave a large DC step while the GBA sound engine is idle (S30 is
    one such capture). An absolute peak threshold mistakes that DC for sound and
    makes an otherwise short SE look infinite. Per-channel median subtraction is
    robust to the offset and does not remove the audible waveform.
    """
    params, samples = read_pcm(path)
    if not samples:
        return {"duration": 0.0, "rms_db": -120.0, "peak": 0, "first": 0.0,
                "last": 0.0, "dc_offset": [0.0] * max(1, params.nchannels)}
    duration = params.nframes / params.framerate
    channels = params.nchannels
    frame_stride = max(1, params.nframes // 400000)
    dc: list[float] = []
    for ch in range(channels):
        values = [float(samples[i * channels + ch]) for i in range(0, params.nframes, frame_stride)]
        values.sort()
        dc.append(values[len(values) // 2] if values else 0.0)
    picked: list[float] = []
    for frame in range(0, params.nframes, frame_stride):
        for ch in range(channels):
            picked.append(float(samples[frame * channels + ch]) - dc[ch])
    rms = math.sqrt(sum(v * v for v in picked) / len(picked)) / 32768.0 if picked else 0.0
    threshold = 220
    first_frame = int(max(0.0, after - 0.05) * params.framerate)
    last_frame = params.nframes - 1
    first = -1
    for frame in range(first_frame, params.nframes):
        base = frame * channels
        if any(abs(samples[base + ch] - dc[ch]) > threshold for ch in range(channels)):
            first = frame
            break
    last = -1
    for frame in range(last_frame, first_frame - 1, -1):
        base = frame * channels
        if any(abs(samples[base + ch] - dc[ch]) > threshold for ch in range(channels)):
            last = frame
            break
    return {
        "duration": round(duration, 3),
        "rms_db": round(20 * math.log10(max(rms, 1e-9)), 1),
        "peak": max(abs(v) for v in picked) if picked else 0,
        "first": round(first / params.framerate, 3) if first >= 0 else 0.0,
        "last": round(last / params.framerate, 3) if last >= 0 else 0.0,
        "dc_offset": [round(v, 2) for v in dc],
    }


def encode_loop(raw: Path, out: Path, period: float, play_start: float) -> dict:
    out.parent.mkdir(parents=True, exist_ok=True)
    start = play_start + 2.0
    tmp = out.with_suffix(".ogg.part")
    if tmp.exists():
        tmp.unlink()
    cmd = [
        FFMPEG, "-y", "-hide_banner", "-loglevel", "error",
        "-ss", f"{start:.3f}", "-i", str(raw),
        "-t", f"{period:.3f}", "-c:a", "libvorbis", "-q:a", "4", "-f", "ogg", str(tmp),
    ]
    proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg loop 失败：{proc.stderr.strip()}")
    if not tmp.exists() or tmp.stat().st_size < 1000:
        raise RuntimeError(f"ffmpeg loop 输出为空：{tmp}")
    os.replace(tmp, out)
    return {
        "file": str(out.relative_to(ROOT)).replace("\\", "/"),
        "bytes": out.stat().st_size,
        "seconds": round(period, 3),
        "start": round(start, 3),
        "loop": True,
        "loop_period": round(period, 3),
        "natural_end": False,
        "warnings": ["循环型 SE，声音鉴赏不会自然结束；已导出完整循环（非 15 秒窗口）"],
    }


def encode(raw: Path, out: Path, kind: str, seconds: float, stats: dict, play_start: float) -> dict:
    out.parent.mkdir(parents=True, exist_ok=True)
    if stats["duration"] < 0.05 or stats["peak"] <= 220:
        raise RuntimeError(f"音频为空：{raw}")
    warnings: list[str] = []
    if kind == "bgm":
        start = max(0.0, play_start)
        length = min(float(seconds), max(0.05, stats["duration"] - start))
        if length + 0.5 < seconds:
            warnings.append(f"raw 只有 {stats['duration']:.2f}s，裁掉导航后不足 {seconds:.0f}s")
    else:
        if stats["first"] <= 0.0:
            raise RuntimeError(f"播放点之后没有检测到声音：{raw}")
        # Do not include menu/A-button audio before play_start. S30's first
        # threshold crossing is 50 ms before play_start because pcm_stats scans
        # a short pre-roll; the actual SE starts after the button press.
        start = max(float(play_start), stats["first"] - 0.02)
        end = min(stats["duration"], stats["last"] + (0.18 if kind == "se" else 0.30))
        length = max(0.05, end - start)
        if length >= seconds - 0.25:
            warnings.append("样本可能被采集窗口截断")
    fade = min(0.08, max(0.01, length * 0.2))
    dc = stats.get("dc_offset") or [0.0]
    # aeval's val() is normalized float here; subtract the raw 16-bit DC divided
    # by full scale. Without the division Vorbis preserves values far above 1.0.
    dc_expr = "|".join(f"val({ch})-{dc[ch] / 32768.0:.8f}" for ch in range(len(dc)))
    af = f"aeval={dc_expr},afade=t=in:st=0:d=0.005,afade=t=out:st={max(0.0, length - fade):.3f}:d={fade:.3f}"
    tmp = out.with_suffix(".ogg.part")
    if tmp.exists():
        tmp.unlink()
    cmd = [
        FFMPEG, "-y", "-hide_banner", "-loglevel", "error",
        "-ss", f"{start:.3f}", "-i", str(raw),
        "-t", f"{length:.3f}", "-af", af, "-c:a", "libvorbis", "-q:a", "4", "-f", "ogg", str(tmp),
    ]
    proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg 失败：{proc.stderr.strip()}")
    if not tmp.exists() or tmp.stat().st_size < 1000:
        raise RuntimeError(f"ffmpeg 输出为空：{tmp}")
    os.replace(tmp, out)
    return {
        "file": str(out.relative_to(ROOT)).replace("\\", "/"),
        "bytes": out.stat().st_size,
        "seconds": round(length, 3),
        "start": round(start, 3),
        "rms_db": stats["rms_db"],
        "loop": False,
        "loop_period": None,
        "natural_end": kind != "bgm",
        "warnings": warnings,
    }


def cleanup_raw(raw: Path) -> None:
    raw.unlink(missing_ok=True)
    raw.with_suffix(".lua").unlink(missing_ok=True)


def extract_se(row: dict, index: int, kind_dir: Path, keep_raw: bool) -> tuple[dict, dict, list[dict]]:
    """Capture a SE until it ends, or export one exact loop when it never ends."""
    base = f"{index + 1:02d}_{row['name']}"
    attempts: list[dict] = []

    raw = kind_dir / f"{base}_a{int(SE_INITIAL_SECONDS)}.wav"
    play_start = run_bizhawk("se", row, index, SE_INITIAL_SECONDS, raw)
    stats = pcm_stats(raw, after=play_start)
    attempts.append({"capture_seconds": SE_INITIAL_SECONDS, "play_start": round(play_start, 3), **stats})
    if capture_ended(stats, SE_INITIAL_SECONDS):
        encoded = encode(raw, AUDIO_ROOT / "se" / f"{row['name']}.ogg", "se", SE_INITIAL_SECONDS, stats, play_start)
        if not keep_raw:
            cleanup_raw(raw)
        return encoded, stats, attempts

    # A short capture that is still sounding may be a long natural SE (S18/S19/S20)
    # or a true loop (S30). Check exact periodicity first, so looping SEs do not
    # get an arbitrary 300-second recording.
    period = detect_loop_period(raw, play_start)
    if period > 0:
        encoded = encode_loop(raw, AUDIO_ROOT / "se" / f"{row['name']}.ogg", period, play_start)
        if not keep_raw:
            cleanup_raw(raw)
        return encoded, stats, attempts

    if not keep_raw:
        cleanup_raw(raw)
    long_raw = kind_dir / f"{base}_b{int(SE_LONG_SECONDS)}.wav"
    long_start = run_bizhawk("se", row, index, SE_LONG_SECONDS, long_raw)
    long_stats = pcm_stats(long_raw, after=long_start)
    attempts.append({"capture_seconds": SE_LONG_SECONDS, "play_start": round(long_start, 3), **long_stats})
    if not capture_ended(long_stats, SE_LONG_SECONDS):
        period = detect_loop_period(long_raw, long_start)
        if period > 0:
            encoded = encode_loop(long_raw, AUDIO_ROOT / "se" / f"{row['name']}.ogg", period, long_start)
            if not keep_raw:
                cleanup_raw(long_raw)
            return encoded, long_stats, attempts
        raise RuntimeError(f"{row['name']} 在 {SE_LONG_SECONDS:.0f}s 内既没有自然结束，也没有稳定循环")
    encoded = encode(long_raw, AUDIO_ROOT / "se" / f"{row['name']}.ogg", "se", SE_LONG_SECONDS, long_stats, long_start)
    if not keep_raw:
        cleanup_raw(long_raw)
    return encoded, long_stats, attempts


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", action="append", choices=["bgm", "se", "voice"],
                        help="只采某一类；可重复。默认全部。")
    parser.add_argument("--max", type=int, default=0, help="每类最多采几项，用于试采。")
    parser.add_argument("--force", action="store_true", help="覆盖已存在的 ogg。")
    parser.add_argument("--keep-raw", action="store_true", help="保留大体积原始 WAV。")
    parser.add_argument("--rom", type=Path, default=ROM)
    parser.add_argument("--state", type=Path, default=STATE)
    parser.add_argument("--report", type=Path, default=WORK / "report.json")
    args = parser.parse_args()

    for path in (args.rom, args.state, BIZHAWK, MANIFEST):
        if not path.exists():
            raise SystemExit(f"缺少文件：{path}")
    kinds = args.only or ["bgm", "se", "voice"]
    manifest = load_manifest()
    WORK.mkdir(parents=True, exist_ok=True)

    report = {
        "generated_at": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "source": {
            "rom": args.rom.name,
            "rom_sha256": sha256(args.rom),
            "state": str(args.state.relative_to(ROOT)).replace("\\", "/"),
            "state_sha256": sha256(args.state),
            "method": "BizHawk 2.11.1 wave dump of the game's own SOUND menu; navigation is trimmed by play_frame; SE captures extend on demand and verify natural silence or an exact loop.",
        },
        "items": [],
        "failures": [],
    }

    for kind in kinds:
        seconds_for = {"bgm": None, "se": SE_INITIAL_SECONDS, "voice": VOICE_SECONDS}[kind]
        rows = manifest[kind]
        if kind == "bgm" and len(rows) != len(BGM_SECONDS):
            raise SystemExit(f"BGM 数量 {len(rows)} 与时长表 {len(BGM_SECONDS)} 不一致")
        if args.max:
            rows = rows[:args.max]
        kind_dir = WORK / ("raw_" + kind)
        kind_dir.mkdir(parents=True, exist_ok=True)
        print(f"[{kind}] {len(rows)} 项")
        for index, row in enumerate(rows):
            out = AUDIO_ROOT / kind / f"{row['name']}.ogg"
            if out.exists() and not args.force:
                print(f"  skip existing {out.relative_to(ROOT)}")
                continue
            try:
                if kind == "se":
                    encoded, stats, attempts = extract_se(row, index, kind_dir, args.keep_raw)
                else:
                    seconds = BGM_SECONDS[index] if kind == "bgm" else float(seconds_for)
                    raw = kind_dir / f"{index + 1:02d}_{row['name']}.wav"
                    play_start = run_bizhawk(kind, row, index, seconds, raw)
                    stats = pcm_stats(raw, after=play_start)
                    attempts = [{"capture_seconds": seconds, "play_start": round(play_start, 3), **stats}]
                    encoded = encode(raw, out, kind, seconds, stats, play_start)
                    if not args.keep_raw:
                        cleanup_raw(raw)
                report["items"].append({
                    "kind": kind,
                    "index": index + 1,
                    "name": row["name"],
                    "target_seconds": BGM_SECONDS[index] if kind == "bgm" else None,
                    "capture_attempts": attempts,
                    "raw": stats,
                    **encoded,
                })
                note = (" warnings=" + "; ".join(encoded["warnings"])) if encoded["warnings"] else ""
                print(f"  wrote {encoded['file']} {encoded['seconds']:.2f}s {encoded['bytes'] / 1e6:.2f} MB{note}")
            except Exception as exc:  # noqa: BLE001 - report and continue other tracks
                message = f"{row['name']}: {exc}"
                print(f"  FAIL {message}", file=sys.stderr)
                report["failures"].append({"kind": kind, "name": row["name"], "error": str(exc)})
                continue

    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"report {args.report} failures={len(report['failures'])} items={len(report['items'])}")
    return 1 if report["failures"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
