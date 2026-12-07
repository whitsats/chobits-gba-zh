#!/usr/bin/env python3
"""生成 port/data/scenes.json（垂直切片），并输出内容覆盖报告。

分工：
  - 台词本身来自 ROM 文本表（`script_corpus.json` 的 `id`），不是手抄；
  - 说话人、背景切换、小游戏触发点是**人工标注**的垂直切片，用于先把
    VN / 触控 / 小游戏 / 存档链路跑通；
  - 背景/CG/BGM/选择支/尾声条件仍属 W1 原生事件反编译缺口，未在此伪造；
  - 已加入的 bgm/se/voice 只是按 audio_manifest.json 的 id 标注的接线样例，
    音频文件缺失时会由运行时统一音频层安静降级。

校验：
    python -B tools/port/build_scenes.py --check    # 只编译与校验，不写 scenes.json
    python -B tools/port/build_scenes.py --verify   # 生成 + 校验 + 写 scenes.json

静态校验覆盖：未知节点类型、重复节点/地点 ID、缺台词、缺资源、缺音频、
空选择、无效跳转、无出口、无输入控制流环、地图禁用项缺原因。
每次运行都会写 `port/build/content-coverage.json`，缺项按数据位置列出。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from collections import Counter
from pathlib import Path

from event_vm_scenes import build_ending_scene, build_vm_scenes

ROOT = Path(__file__).resolve().parents[2]
CORPUS = ROOT / "port" / "data" / "script_corpus.json"
EVENT_GROUPS = ROOT / "port" / "data" / "event_groups.json"
OUT = ROOT / "port" / "data" / "scenes.json"
ASSETS = ROOT / "port" / "assets" / "manifest.json"
AUDIO = ROOT / "port" / "data" / "audio_manifest.json"
REPORT = ROOT / "port" / "build" / "content-coverage.json"
EVENT_VM = ROOT / "port" / "data" / "event_vm.json"

NODE_TYPES = {"say", "choice", "jump", "branch", "set", "flag", "minigame", "map", "end", "vm"}
STAT_KEYS = ("money", "intelligence", "affection", "trust")
MINIGAME_MODES = ("morning_exercise", "sumomo_dance")
CONDITION_KEYS = {"all", "any", "not", "flag", "not_flag", "day", "period", "stat", "op", "value"}
STAT_OPS = {">=", ">", "<=", "<", "==", "!="}
BLOCKED_REASON = (
    "地点剧情已由 ROM 文本组（event_g038…event_g1140）接管；"
    "但该地点的原生日程函数/旗标/数值/选项跳转仍未从 Event*/day*/SelectDay* 反编译，"
    "因此不能声称整条地点路线已还原。见 docs/analysis/w1-native-events.md"
)

# 地点 -> 文本组。每组都有 line_ids / 文本槽偏移，可回查 event_groups.json 与 ROM。
# 这些只是该地点最早可直接读出地点名的文本组，不是原生日程函数的入口。
LOCATION_GROUPS = {
    "kouenn": "g0172",
    "yama": "g0791",
    "chiroru": "g0057",
    "ekimae": "g0173",
    "gabu": "g0091",
    "yorokonde": "g0105",
    "dress": "g0093",
    "shop": "g0420",
    "home": "g0038",
}

SPEAKERS = {
    "秀树": {"face": ["05_kao_rgba", "KAO_moto_aob_f00"]},
    "唧": {"portrait": ["04_chii_bust_rgba", "00_BU_motohuku_bust04"]},
    "新保": {"face": ["05_kao_rgba", "KAO_sinnbo_aob_f00"]},
    "丝茉茉": {"face": ["05_kao_rgba", "KAO_smo_aob_f00"]},
    "稔": {"face": ["05_kao_rgba", "KAO_koku_aob_f00"]},
    "柚姬": {"face": ["05_kao_rgba", "KAO_yu_aob_f00"]},
    "旁白": {},
}

# (文本槽偏移, 说话人, 额外节点字段)
PROLOGUE = [
    (0x4F44C, "秀树", {"cg": ["02_prologue", "000_pro_grp00"], "bgm": "B15", "se": "S07", "voice": "V03"}),
    (0x4F470, "秀树", {}),
    (0x4F4A8, "秀树", {"cg": ["02_prologue", "001_pro_grp01"]}),
    (0x4F4BC, "秀树", {}),
    (0x4F4E0, "秀树", {}),
    (0x4F504, "秀树", {"cg": ["02_prologue", "002_pro_grp02"]}),
    (0x4F538, "秀树", {}),
    (0x4F55C, "秀树", {}),
    (0x4F578, "秀树", {}),
    (0x4F594, "秀树", {}),
    (0x4F5C8, "秀树", {}),
    (0x4F5E0, "秀树", {"cg": ["02_prologue", "003_pro_grp03"]}),
    (0x4F5F4, "秀树", {}),
    (0x4F5FC, "秀树", {"cg": ["02_prologue", "004_pro_grp04"]}),
    (0x4F628, "秀树", {}),
    (0x4F654, "秀树", {}),
    (0x4F674, "秀树", {}),
    (0x4F694, "秀树", {}),
    (0x4F6A4, "秀树", {}),
    (0x4F6C4, "秀树", {}),
    (0x4F6EC, "秀树", {}),
    (0x4F6F8, "秀树", {}),
    (0x4F728, "秀树", {}),
    (0x4F748, "秀树", {}),
    (0x4F778, "秀树", {}),
    (0x4F7A0, "秀树", {}),
    (0x4F7D8, "秀树", {}),
    (0x4F7F4, "秀树", {"cg": ["02_cg", "174_grp149"]}),
    (0x4F808, "秀树", {}),
    (0x4F828, "秀树", {}),
    (0x4F83C, "秀树", {}),
    (0x4F84C, "秀树", {"cg": ["02_prologue", "007_pro_grp07"]}),
    (0x4F860, "秀树", {}),
    (0x4F88C, "秀树", {}),
    (0x4F8B8, "秀树", {}),
    (0x4F8C0, "秀树", {}),
    (0x4F8F4, "秀树", {}),
    (0x4F910, "秀树", {}),
    (0x4F934, "秀树", {}),
    (0x4F960, "秀树", {}),
    (0x4F980, "秀树", {}),
    (0x4F998, "秀树", {}),
    (0x4F9C8, "秀树", {}),
    (0x4F9D4, "秀树", {"cg": ["02_cg", "131_grp116"]}),
    (0x4F9E0, "秀树", {}),
    (0x4FA04, "唧", {"cg": ["02_prologue", "012_pro_grp12"], "voice": "V01"}),
    (0x4FA10, "秀树", {}),
    (0x4FA30, "秀树", {}),
    (0x4FA54, "秀树", {}),
    (0x4FA8C, "秀树", {}),
    (0x4FAAC, "秀树", {}),
    (0x4FAD4, "秀树", {}),
    (0x4FAF0, "秀树", {"background": ["01_bg", "BG_motoheya_m"]}),
    (0x4FB00, "秀树", {}),
    (0x4FB24, "秀树", {}),
    (0x4FB3C, "秀树", {}),
    (0x4FB44, "秀树", {}),
    (0x4FB5C, "秀树", {}),
    (0x4FB68, "秀树", {}),
    (0x4FB84, "秀树", {}),
    (0x4FB8C, "秀树", {}),
    (0x4FBB0, "秀树", {}),
    (0x4FBD8, "秀树", {}),
    (0x4FBFC, "唧", {}),
    (0x4FC04, "唧", {}),
    (0x4FC0C, "秀树", {}),
    (0x4FC1C, "秀树", {}),
    (0x4FC40, "秀树", {}),
    (0x4FC64, "秀树", {}),
    (0x4FC80, "秀树", {}),
    (0x4FCA0, "秀树", {}),
    (0x4FCC8, "秀树", {}),
    (0x4FCF0, "秀树", {}),
    (0x4FD08, "秀树", {}),
    (0x4FD14, "秀树", {}),
    (0x4FD48, "唧", {}),
    (0x4FD50, "秀树", {"cg": ["02_cg", "114_grp99"]}),
    (0x4FD7C, "新保", {"background": ["01_bg", "BG_motoheya_m"]}),
    (0x4FDA4, "新保", {}),
    (0x4FDC0, "秀树", {}),
    (0x4FDD8, "旁白", {"cg": ["02_cg", "015_grp00"]}),
    (0x4FE04, "旁白", {}),
    (0x4FE28, "新保", {}),
    (0x4FE58, "旁白", {}),
    (0x4FE80, "旁白", {}),
    (0x4FE9C, "秀树", {"background": ["01_bg", "BG_motoheya_m"]}),
    (0x4FEB4, "秀树", {}),
    (0x4FEE4, "新保", {}),
    (0x4FEEC, "新保", {}),
    (0x4FEFC, "新保", {}),
    (0x4FF24, "新保", {}),
    (0x4FF54, "新保", {}),
    (0x4FF7C, "新保", {}),
    (0x4FF9C, "秀树", {}),
    (0x4FFA8, "秀树", {}),
    (0x4FFD4, "新保", {}),
    (0x4FFEC, "唧", {}),
    (0x4FFF4, "秀树", {}),
    (0x4FFFC, "新保", {}),
    (0x50018, "秀树", {}),
    (0x50040, "新保", {}),
    (0x5005C, "秀树", {}),
    (0x50088, "新保", {"cg": ["02_cg", "016_grp01"]}),
    (0x500B4, "新保", {}),
    (0x500DC, "新保", {}),
    (0x5010C, "秀树", {}),
    (0x50130, "秀树", {}),
    (0x5015C, "新保", {"cg": ["02_cg", "017_grp02"]}),
    (0x50178, "秀树", {}),
    (0x5018C, "新保", {}),
    (0x501C0, "秀树", {}),
    (0x501E8, "秀树", {}),
    (0x501F8, "新保", {"background": ["01_bg", "BG_motoheya_m"]}),
    (0x50220, "新保", {}),
    (0x50234, "丝茉茉", {}),
    (0x5023C, "丝茉茉", {}),
    (0x50248, "丝茉茉", {}),
    (0x5025C, "秀树", {"cg": ["02_cg", "018_grp03"]}),
    (0x50264, "旁白", {}),
    (0x5027C, "旁白", {}),
    (0x5029C, "旁白", {}),
    (0x502AC, "旁白", {}),
    (0x502C8, "旁白", {}),
    (0x502D4, "新保", {}),
    (0x502F8, "秀树", {}),
    (0x50300, "新保", {"cg": ["02_cg", "116_grp101"]}),
    (0x5032C, "秀树", {}),
    (0x50344, "新保", {}),
    (0x5036C, "秀树", {}),
    (0x50384, "新保", {}),
    (0x503AC, "新保", {"background": ["01_bg", "BG_motoheya_m"]}),
    (0x503D0, "新保", {}),
    (0x503F4, "秀树", {}),
    (0x50414, "新保", {}),
    (0x50440, "秀树", {}),
    (0x5044C, "秀树", {"background": ["01_bg", "BG_koku_m"]}),
    (0x50480, "秀树", {}),
    (0x5049C, "秀树", {}),
    (0x504C8, "旁白", {}),
    (0x504D4, "柚姬", {}),
    (0x504F0, "秀树", {}),
    (0x50508, "柚姬", {}),
    (0x50530, "秀树", {"background": ["01_bg", "BG_minoheya"]}),
    (0x50540, "秀树", {}),
    (0x50558, "稔", {"cg": ["02_cg", "027_grp12"]}),
    (0x5057C, "秀树", {}),
    (0x50584, "柚姬", {}),
    (0x50590, "秀树", {}),
    (0x505A4, "稔", {}),
    (0x505B8, "秀树", {"background": ["01_bg", "BG_minoheya"]}),
    (0x505E8, "稔", {}),
    (0x50600, "秀树", {}),
    (0x50614, "稔", {}),
    (0x50644, "稔", {}),
    (0x50664, "稔", {}),
    (0x50690, "秀树", {}),
    (0x5069C, "秀树", {}),
    (0x506C4, "稔", {"cg": ["02_cg", "117_grp102"]}),
    (0x506EC, "秀树", {}),
    (0x50720, "秀树", {"background": ["01_bg", "BG_minoheya"]}),
    (0x50750, "秀树", {}),
    (0x50770, "柚姬", {}),
    (0x5078C, "稔", {}),
    (0x50794, "秀树", {"cg": ["02_cg", "019_grp04"]}),
    (0x507B8, "柚姬", {}),
    (0x507DC, "秀树", {}),
    (0x50804, "柚姬", {}),
    (0x50838, "秀树", {}),
    (0x50844, "秀树", {}),
    (0x5084C, "柚姬", {}),
    (0x50854, "柚姬", {}),
    (0x50878, "稔", {}),
    (0x50884, "旁白", {"background": ["01_bg", "BG_minoheya"]}),
    (0x50898, "旁白", {}),
    (0x508A8, "秀树", {}),
    (0x508C8, "旁白", {}),
    (0x508D8, "稔", {}),
    (0x508F0, "旁白", {"cg": ["02_cg", "020_grp05"]}),
    (0x508FC, "柚姬", {}),
    (0x5091C, "稔", {}),
    (0x5092C, "柚姬", {}),
    (0x50948, "稔", {}),
    (0x50960, "柚姬", {}),
    (0x50968, "秀树", {"background": ["01_bg", "BG_minoheya"]}),
    (0x50988, "稔", {}),
    (0x50998, "稔", {}),
    (0x509C0, "柚姬", {}),
    (0x509E0, "秀树", {}),
    (0x50A04, "秀树", {}),
    (0x50A24, "稔", {}),
    (0x50A2C, "秀树", {}),
    (0x50A50, "柚姬", {}),
    (0x50A84, "秀树", {}),
    (0x50A9C, "稔", {}),
    (0x50AC8, "稔", {}),
    (0x50AE8, "稔", {}),
    (0x50B14, "秀树", {}),
    (0x50B34, "秀树", {"background": ["01_bg", "BG_koku_m"]}),
    (0x50B58, "稔", {}),
    (0x50B8C, "稔", {}),
    (0x50BAC, "秀树", {}),
    (0x50BC4, "秀树", {}),
    (0x50BDC, "稔", {}),
    (0x50BF8, "柚姬", {}),
    (0x50C08, "秀树", {}),
    (0x50C1C, "柚姬", {}),
    (0x50C2C, "稔", {}),
    (0x50C50, "秀树", {}),
    (0x50C60, "稔", {}),
    (0x50C6C, "秀树", {}),
    (0x50C8C, "唧", {}),
    (0x50CAC, "秀树", {}),
    (0x50CC4, "稔", {}),
    (0x50CE0, "稔", {}),
    (0x50D18, "稔", {}),
    (0x50D3C, "稔", {}),
    (0x50D64, "秀树", {}),
    (0x50D78, "秀树", {}),
    (0x50D84, "柚姬", {}),
    (0x50D98, "秀树", {"background": ["01_bg", "BG_motoheya_n"]}),
    (0x50DA8, "丝茉茉", {}),
    (0x50DC0, "秀树", {}),
    (0x50DCC, "丝茉茉", {}),
    (0x50DF8, "丝茉茉", {}),
    (0x50E18, "秀树", {}),
    (0x50E48, "丝茉茉", {}),
    (0x50E70, "秀树", {}),
    (0x50E90, "丝茉茉", {}),
    (0x50EB0, "秀树", {}),
    (0x50ECC, "新保", {}),
    (0x50EF8, "秀树", {}),
    (0x50F04, "秀树", {}),
    (0x50F34, "新保", {}),
    (0x50F54, "新保", {}),
    (0x50F84, "秀树", {}),
    (0x50F90, "新保", {}),
    (0x50FA0, "秀树", {}),
    (0x50FAC, "秀树", {}),
    (0x50FD4, "新保", {}),
    (0x5100C, "秀树", {}),
    (0x51014, "新保", {}),
    (0x5104C, "新保", {}),
    (0x51084, "秀树", {}),
    (0x510B4, "新保", {}),
    (0x510E8, "新保", {}),
    (0x5111C, "新保", {}),
    (0x5112C, "新保", {}),
    (0x5115C, "秀树", {}),
    (0x51170, "丝茉茉", {}),
    (0x51190, "新保", {}),
    (0x51198, "秀树", {}),
    (0x511C8, "新保", {}),
    (0x511E4, "秀树", {}),
    (0x51200, "新保", {}),
    (0x51220, "新保", {}),
    (0x5124C, "秀树", {}),
    (0x51270, "新保", {}),
    (0x51290, "新保", {}),
    (0x512C4, "新保", {}),
    (0x512E8, "秀树", {}),
    (0x51308, "新保", {}),
    (0x51328, "新保", {}),
    (0x5134C, "秀树", {}),
    (0x51360, "秀树", {}),
    (0x51370, "秀树", {}),
    (0x51390, "秀树", {}),
    (0x51398, "丝茉茉", {}),
    (0x513C0, "丝茉茉", {}),
    (0x513E4, "秀树", {}),
    (0x513EC, "丝茉茉", {}),
    (0x5140C, "丝茉茉", {}),
    (0x51430, "丝茉茉", {}),
    (0x51458, "丝茉茉", {"text": "请点一下右边的「和唧对话」按钮哦！", "highlight": "chii"}),
    (0x51480, "丝茉茉", {}),
    (0x514AC, "丝茉茉", {}),
    (0x514CC, "丝茉茉", {"text": "来，主人，点一下「和唧对话」按钮吧！", "highlight": "chii"}),
    (0x514F8, "秀树", {}),
    (0x51504, "丝茉茉", {}),
    (0x51524, "丝茉茉", {}),
    (0x51558, "秀树", {}),
    (0x51570, "秀树", {}),
    (0x51594, "秀树", {}),
    (0x515A8, "唧", {}),
    (0x515B0, "秀树", {}),
    (0x515B4, "秀树", {}),
    (0x515CC, "唧", {}),
    (0x515D4, "丝茉茉", {}),
    (0x515EC, "秀树", {}),
    (0x515FC, "丝茉茉", {}),
    (0x51628, "丝茉茉", {}),
    (0x51648, "丝茉茉", {}),
    (0x5167C, "丝茉茉", {}),
    (0x5169C, "秀树", {}),
    (0x516AC, "秀树", {}),
    (0x516CC, "秀树", {}),
    (0x516E8, "秀树", {}),
    (0x51710, "秀树", {}),
    (0x5172C, "丝茉茉", {}),
    (0x51744, "秀树", {})
]

DAY1_MORNING = [
    (0x51750, "丝茉茉", {"bgm": "B02"}),
    (0x51784, "秀树", {}),
    (0x51794, "丝茉茉", {}),
    (0x517B8, "丝茉茉", {}),
    (0x517E4, "秀树", {}),
    (0x517F4, "秀树", {}),
    (0x51808, "丝茉茉", {}),
    (0x51828, "丝茉茉", {}),
    (0x5184C, "秀树", {}),
    (0x5186C, "丝茉茉", {}),
    (0x51890, "秀树", {}),
    (0x518B4, "丝茉茉", {}),
    (0x518E4, "丝茉茉", {}),
    (0x518F8, "秀树", {}),
    (0x51918, "丝茉茉", {}),
    (0x51938, "秀树", {}),
    (0x51948, "秀树", {}),
    (0x5195C, "丝茉茉", {}),
    (0x51988, "秀树", {}),
    (0x51994, "丝茉茉", {}),
    (0x519A0, "丝茉茉", {}),
    (0x519C0, "丝茉茉", {}),
    (0x519DC, "秀树", {}),
    (0x519F4, "丝茉茉", {}),
    (0x51A04, "秀树", {}),
    (0x51A24, "丝茉茉", {}),
    (0x51A50, "丝茉茉", {}),
    (0x51A6C, "丝茉茉", {}),
]


def line_id(offset: int) -> str:
    return f"AOCJ:{offset:08x}"


def say_nodes(rows: list[tuple[int, str, dict]]) -> list[dict]:
    nodes = []
    for offset, speaker, extra in rows:
        line = line_id(offset)
        # 稳定节点 ID：台词 key 在场景内唯一，插入/重排不会让旧档指向别的台词。
        node = {"id": f"say:{line}", "type": "say", "speaker": speaker, "line": line}
        node.update(extra)
        nodes.append(node)
    return nodes


EXTRA = ROOT / "data" / "translation-extra.jsonl"

# 地图地点名以 v0.9.6 的界面译稿为准：translation-extra.jsonl 中与日文完全同名的条目。
LOCATION_JA = {
    "kouenn": "公園",
    "yama": "山谷書店",
    "chiroru": "チロル",
    "ekimae": "駅前",
    "gabu": "ガブ城ヶ崎",
    "koku": "国分寺邸",
    "seki": "　　関予備校",
    "yorokonde": "よろこんで",
    "shop": "オンラインショッピング",
}
# 译稿没有独立的「着替え」界面条目；正文统一把 着替え 译作「换衣服」。回家是移植层出口。
# DUKLYON 是地图和最新正文译稿（AOCJ:000629c8）共用的店名。
LOCATION_FALLBACK = {"dress": "换衣服", "home": "回家", "duk": "DUKLYON"}


def load_extra() -> dict[str, str]:
    rows = []
    if EXTRA.exists():
        rows = [json.loads(line) for line in EXTRA.read_text(encoding="utf-8").splitlines() if line.strip()]
    return {str(row["ja"]): str(row["zh"]) for row in rows if row.get("ja") and row.get("zh")}


def build_ui(extra: dict[str, str]) -> dict:
    periods = []
    for key, fallback in (("朝", "上午"), ("昼", "下午"), ("夜", "晚上")):
        found = ""
        for ja, zh in extra.items():
            if not re.fullmatch(r"[０-９0-9]+日目（" + key + "）", ja):
                continue
            match = re.match(r"^第[0-9]+天\s+(.+)$", zh)
            if match:
                found = match.group(1)
        periods.append(found or fallback)
    locations = {location_id: extra.get(ja, "").strip() for location_id, ja in LOCATION_JA.items()}
    locations.update(LOCATION_FALLBACK)
    return {"periods": periods, "locations": locations}


def load_event_vm() -> dict | None:
    """Load the authoritative VM layer produced by build_event_vm.py."""
    if not EVENT_VM.exists():
        return None
    data = json.loads(EVENT_VM.read_text(encoding="utf-8"))
    return data if isinstance(data, dict) and isinstance(data.get("events"), dict) else None


def _day_entry(vm: dict | None, day: int) -> dict:
    row = ((vm or {}).get("days") or {}).get(f"day{day:02d}")
    if not row:
        return {
            "status": "unknown",
            "scene": None,
            "events": [],
            "reason": "VM day symbol not decoded",
        }
    return {
        "status": "vm_decoded" if row.get("flow") else "vm_no_events",
        "scene": f"vm_day{day:02d}",
        "flow_scene": f"vm_day{day:02d}_flow" if row.get("flow") else None,
        "entry": row.get("entry"),
        "body": row.get("body"),
        "events": row.get("events", []),
        "flow": row.get("flow"),
        "evidence": "dayNN VM bytecode; every Event call has a ROM address and condition",
    }


def load_event_groups() -> dict | None:
    if not EVENT_GROUPS.exists():
        return None
    data = json.loads(EVENT_GROUPS.read_text(encoding="utf-8"))
    return data if isinstance(data, dict) and isinstance(data.get("groups"), list) else None


def build_event_scenes(groups_doc: dict | None) -> dict[str, dict]:
    """每个 ROM 文本组一个 VN 场景，按指针表顺序串起来。

    这里只使用 event_groups.json 已有的 line_ids / offsets；不添加旗标、数值、
    CG/BGM 或选项跳转，因为那些没有从原生函数证明。组内台词原样交给运行时，
    场景标题显示组号与已证日期（若有）。
    """
    if not groups_doc:
        return {}
    rows = [row for row in groups_doc["groups"] if 38 <= int(row["id"][1:]) <= 1140]
    scenes: dict[str, dict] = {}
    for index, row in enumerate(rows):
        group_id = str(row["id"])
        scene_id = f"event_{group_id}"
        next_row = rows[index + 1] if index + 1 < len(rows) else None
        day = row.get("day")
        # 同一个文本槽可能在组内出现多次（指针表重复引用）；节点 id 必须带组内序号，
        # 文本仍用 line_id，运行时按同一槽位重复显示。
        nodes = [
            {
                "id": f"say:{line_id}:{position}",
                "type": "say",
                "speaker": "",
                "line": str(line_id),
                "source_offset": f"0x{int(offset):05x}",
            }
            for position, (line_id, offset) in enumerate(zip(row["line_ids"], row["line_offsets"]))
        ]
        nodes.append({
            "id": f"jump:{next_row['id'] if next_row else 'script_archive'}",
            "type": "jump",
            "scene": f"event_{next_row['id']}" if next_row else "script_archive",
            "node": 0,
        })
        scenes[scene_id] = {
            "kind": "vn",
            "title": group_id,  # 生成标识，不当作待翻译 UI 文案；日期/证据在 day_status/source 里

            "day": int(day) if day is not None else 0,
            "period": 0,
            "day_status": "proven" if day is not None else "unknown",
            "background": ["01_bg", "BG_motoheya_m"],
            "source": {
                "kind": "text_pointer_group",
                "group": group_id,
                "start_ref": int(row["start_ref"]),
                "end_ref": int(row["end_ref"]),
                "first_offset": f"0x{int(row['first_offset']):05x}",
                "last_offset": f"0x{int(row['last_offset']):05x}",
            },
            "nodes": nodes,
        }
    return scenes


def build(corpus: dict, extra: dict[str, str]) -> dict:
    ui = build_ui(extra)
    translated_total = sum(1 for row in corpus["lines"] if str(row.get("zh", "")).strip())
    # pos 是气泡中心（兼容旧布局）。anchor/side 直接指向 4:3 底图上的建筑：
    # 公园在左上树丛；山谷书店/奇洛儿/站前/咬城崎在对应店铺；乐意之至/换衣服/
    # 网上购物/回家在底排建筑。9 个地点落在 6 栋建筑上，竖向叠放的气泡保持可点击间距。
    # 气泡最终宽高由 map_screen.gd 按文本实测尺寸决定，不写死四字假设。
    locations = [
        {"id": "kouenn", "name": ui["locations"]["kouenn"], "pos": [0.12, 0.16], "anchor": [0.12, 0.16], "side": "center", "scene": "event_g0172"},
        {"id": "yama", "name": ui["locations"]["yama"], "pos": [0.415, 0.77], "anchor": [0.415, 0.77], "side": "center", "scene": "event_g0791"},
        {"id": "chiroru", "name": ui["locations"]["chiroru"], "pos": [0.465, 0.88], "anchor": [0.465, 0.88], "side": "center", "scene": "event_g0057"},
        {"id": "ekimae", "name": ui["locations"]["ekimae"], "pos": [0.82, 0.78], "anchor": [0.82, 0.78], "side": "center", "scene": "event_g0173"},
        {"id": "gabu", "name": ui["locations"]["gabu"], "pos": [0.81, 0.55], "anchor": [0.81, 0.55], "side": "center", "scene": "event_g0091"},
        {"id": "yorokonde", "name": ui["locations"]["yorokonde"], "pos": [0.10, 0.80], "anchor": [0.10, 0.80], "side": "center", "scene": "event_g0105"},
        {"id": "dress", "name": ui["locations"]["dress"], "pos": [0.595, 0.66], "anchor": [0.595, 0.66], "side": "center", "scene": "event_g0093"},
        {"id": "shop", "name": ui["locations"]["shop"], "pos": [0.81, 0.66], "anchor": [0.81, 0.66], "side": "center", "scene": "event_g0420"},
        {"id": "home", "name": ui["locations"]["home"], "pos": [0.82, 0.88], "anchor": [0.82, 0.88], "side": "center", "scene": "event_g0038"},
    ]
    # 每个地点都接到一个真实文本组（可回查 line_ids/偏移），但该地点的完整日程、
    # 旗标、数值与选项跳转仍未从原生函数解出，所以 reason 写清边界，不写成“已完成”。
    for location in locations:
        location["reason"] = (
            f"已接入文本组 {LOCATION_GROUPS[location['id']]}（ROM 文本指针层，"
            "可在 event_groups.json 回查 line_ids/offset）；原生日程函数与状态效果未解，"
            "详见 docs/analysis/w1-native-events.md"
        )
        location["evidence"] = {
            "kind": "text_pointer_group",
            "group": LOCATION_GROUPS[location["id"]],
        }
    scenes = {
        "prologue": {
            "kind": "vn",
            "title": "序章",
            "day": 0,
            "period": 0,
            "background": ["02_prologue", "000_pro_grp00"],
            "op": {
                "id": "op_hands",
                "fps": 12.0,
                "frame_count": 28,
                "background_category": "04_op_hands_anim_bg",
                "overlay_category": "04_op_hands_anim_rgba",
            },
            "nodes": say_nodes(PROLOGUE) + [
                {"id": "jump:day01_flow", "type": "jump", "scene": "vm_day01_flow"}
            ],
        },
        "day1_morning": {
            "kind": "vn",
            "title": f"第 1 天 · {ui['periods'][0]}",
            "day": 1,
            "period": 0,
            "background": ["01_bg", "BG_motoheya_m"],
            "nodes": say_nodes(DAY1_MORNING) + [
                {
                    "id": "minigame:morning_exercise:1",
                    "type": "minigame",
                    "mode": "morning_exercise",
                    "level": 1,
                    "se": "S07",
                    "on_win": {"scene": "day1_morning", "node": len(DAY1_MORNING) + 1},
                },
                {
                    "id": "training:day1",
                    "type": "choice",
                    "prompt": "今天的成长",
                    "training": True,
                    "options": [
                        {"id": "int", "text": "知能训练（知能 +3）",
                         "scene": "day1_morning", "node": len(DAY1_MORNING) + 2,
                         "training": "intelligence"},
                        {"id": "trust", "text": "信赖训练（信赖 +3）",
                         "scene": "day1_morning", "node": len(DAY1_MORNING) + 4,
                         "training": "trust"},
                        {"id": "aff", "text": "感情训练（感情 +3）",
                         "scene": "day1_morning", "node": len(DAY1_MORNING) + 6,
                         "training": "affection"},
                        {"id": "rest", "text": "休息（不增加属性）",
                         "scene": "day1_morning", "node": len(DAY1_MORNING) + 8,
                         "training": "rest"},
                    ],
                },
                {"id": "train:day1:int", "type": "set", "stat": "intelligence", "delta": 3},
                {"id": "train:day1:jump:int", "type": "jump", "scene": "day1_map", "node": 0},
                {"id": "train:day1:trust", "type": "set", "stat": "trust", "delta": 3},
                {"id": "train:day1:jump:trust", "type": "jump", "scene": "day1_map", "node": 0},
                {"id": "train:day1:aff", "type": "set", "stat": "affection", "delta": 3},
                {"id": "train:day1:jump:aff", "type": "jump", "scene": "day1_map", "node": 0},
                {"id": "train:day1:jump:rest", "type": "jump", "scene": "day1_map", "node": 0},
            ],
        },
        "day1_map": {"kind": "map", "map": "day1"},
        "slice_end": {
            "kind": "vn",
            "title": "切片终点",
            "day": 1,
            "period": 1,
            "background": ["01_bg", "BG_motoheya_m"],
            "nodes": [{
                "id": "end:slice_end",
                "type": "end",
                "bgm": "B20",
                "title": "垂直切片到此",
                "text": f"序章全 {len(PROLOGUE)} 句、第 1 天{ui['periods'][0]}、醒神操与行动地图已接入。\n"
                        "后续地点剧情、CG/BGM 与尾声条件仍需 W1 原生事件反编译；0x731a04 已确认是场景图形数据表，不是事件 VM。",
            }],
        },
    }

    # 文本组层：每个组一个 VN 场景，按 ROM 文本指针表顺序串接。
    # 只含可回查的 line_ids/offset；没有把旗标/数值/CG/BGM/选项伪造成原生数据。
    event_groups = load_event_groups()
    event_scenes = build_event_scenes(event_groups)
    scenes.update(event_scenes)

    # Daily growth: the guide's daily 育成 option.  A synthetic scene keeps the
    # choice/flags/stats in the same node format the VN and reachability model
    # already execute.
    scenes["vm_DailyTraining"] = {
        "kind": "vn",
        "title": "每日育成",
        "day": 0,
        "period": 0,
        "nodes": [
            {"id": "daily_training:choice", "type": "choice", "prompt": "今天的育成",
             "training": True,
             "options": [
                 {"id": "int", "text": "知能训练（知能 +5）", "scene": "vm_DailyTraining",
                  "node": 1, "training": "intelligence"},
                 {"id": "trust", "text": "信赖训练（信赖 +5）", "scene": "vm_DailyTraining",
                  "node": 3, "training": "trust"},
                 {"id": "aff", "text": "感情训练（感情 +5）", "scene": "vm_DailyTraining",
                  "node": 5, "training": "affection"},
                 {"id": "rest", "text": "休息（不增加属性）", "scene": "vm_DailyTraining",
                  "node": 7, "training": "rest"},
             ]},
            {"id": "daily_training:int", "type": "set", "stat": "intelligence", "delta": 5},
            {"id": "daily_training:int_end", "type": "jump", "scene": "vm_DailyTraining", "node": 7},
            {"id": "daily_training:trust", "type": "set", "stat": "trust", "delta": 5},
            {"id": "daily_training:trust_end", "type": "jump", "scene": "vm_DailyTraining", "node": 7},
            {"id": "daily_training:aff", "type": "set", "stat": "affection", "delta": 5},
            {"id": "daily_training:aff_end", "type": "jump", "scene": "vm_DailyTraining", "node": 7},
            {"id": "daily_training:end", "type": "end", "title": "每日育成",
             "text": "今天的育成结束了。"},
        ],
    }

    # VM layer: Event*/day*/SelectDay*/ending are executed by 0x8003dc4.  The
    # generated nodes carry the original call addresses; this is the
    # authoritative event layer, while event_groups stays as a text fallback.
    vm = load_event_vm()
    vm_scenes = build_vm_scenes(vm) if vm else {}
    if vm_scenes:
        scenes.update(vm_scenes)
        scenes["vm_ending"] = build_ending_scene(vm)

    # 全文本档案：把尚未进入人工标注场景的译稿条目按 ROM 顺序补进来，
    # 保证运行时可显示 v0.9.6 的全部译文，而不是只覆盖垂直切片。
    touch_prompts = {
        node["line"]: node["text"] for node in scenes["prologue"]["nodes"]
        if node.get("highlight") == "chii" and "text" in node
    }
    used = set()
    for scene in scenes.values():
        if scene.get("kind") != "vn":
            continue
        for node in scene.get("nodes", []):
            if node.get("type") == "say":
                used.add(str(node["line"]))
                if node["line"] in touch_prompts:
                    node["text"] = touch_prompts[node["line"]]
                    node["highlight"] = "chii"
    archive_nodes = [
        {"id": f"say:{row['id']}", "type": "say", "speaker": "", "line": str(row["id"])}
        for row in corpus["lines"]
        if str(row.get("zh", "")).strip() and str(row["id"]) not in used
    ]
    scenes["script_archive"] = {
        "kind": "vn",
        "title": "剧本档案 · v0.9.6 全文本",
        "entry": "title",
        "day": 0,
        "period": 0,
        "background": ["01_bg", "BG_motoheya_m"],
        "nodes": archive_nodes + [{
            "id": "end:script_archive",
            "type": "end",
            "title": "剧本档案结束",
            "text": f"已覆盖 v0.9.6 译稿全部 {translated_total} 条文本。"
                    "未标注说话人/背景的条目按 ROM 文本表原顺序排列。",
        }],
    }

    return {
        "version": 1,
        "content_version": 1,
        "source": {
            "note": (
                "台词取自 ROM 文本表（v0.9.6 全量重译）；说话人/场景切换/小游戏触发为人工标注；"
                "event_g038…event_g1140 保留为文本指针层回退。VM 层由 0x8003dc4 解释器执行："
                "opcode 表 0x93690，符号表 0x4d140，字节码基址 ROM 0x6fffdc；0x36 是 call，"
                "参数是符号索引。Event*/day*/SelectDay*/ending 都是 0x32 VM 入口，"
                "scenes.json 的 vm_* 场景及 days/endings 由 event_script_disasm.json 生成。"
            ),
            "corpus": "res://data/script_corpus.json",
            "event_groups": "res://data/event_groups.json",
            "event_vm": "res://data/event_vm.json",
            "event_script_disasm": "res://data/event_script_disasm.json",
            "event_layer": {
                "kind": "vm_bytecode",
                "vm_loop": "0x08003dc4",
                "opcode_table": "0x093690",
                "symbol_table": "0x04d140",
                "bytecode_base_file": "0x6fffdc",
                "groups": len(event_scenes),
                "vm_scenes": len(vm_scenes),
                "vm_events": len((vm or {}).get("events", {})),
                "vm_days": len((vm or {}).get("days", {})),
                "vm_selects": len((vm or {}).get("selects", {})),
                "vm_endings": len((vm or {}).get("endings", [])),
                "events_missing": (vm or {}).get("stats", {}).get("events_missing", []),
                "native_events_decoded": bool(vm),
            },
        },
        "start": "prologue",
        "ui": ui,
        "speakers": SPEAKERS,
        "scenes": scenes,
        "maps": {
            "day1": {
                "title": f"第 1 天 · {ui['periods'][1]}",
                "day": 1,
                "period": 1,
                "background": ["01_ui_screens", "map_town_zoomed"],
                "locations": locations,
            }
        },
        # 逐日状态来自 VM 的 dayNN 入口；EventNNN 调用及其条件都带 ROM 地址。
        # 文本组不再决定日期：VM 没有解出的日子才标 unknown。
        "days": {
            str(day): _day_entry(vm, day)
            for day in range(1, 15)
        },
        "endings": (vm or {}).get("endings", []),
        "vm": {
            "source": "res://data/event_script_disasm.json",
            "disasm_script": "tools/port/disasm_event_vm.py",
            "events": sorted((vm or {}).get("events", {}).keys()),
            "missing_events": (vm or {}).get("stats", {}).get("events_missing", []),
            "days": sorted((vm or {}).get("days", {}).keys()),
            "selects": sorted((vm or {}).get("selects", {}).keys()),
            "endings": len((vm or {}).get("endings", [])),
        },
    }


def load_asset_index() -> set[tuple[str, str]] | None:
    if not ASSETS.exists():
        return None
    data = json.loads(ASSETS.read_text(encoding="utf-8"))
    rows = data.get("assets", []) if isinstance(data, dict) else []
    return {
        (str(row.get("category", "")), str(row.get("id", "")))
        for row in rows
        if isinstance(row, dict) and row.get("category") and row.get("id")
    }


def load_audio_index() -> dict[str, set[str]] | None:
    if not AUDIO.exists():
        return None
    data = json.loads(AUDIO.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        return None
    return {
        kind: {
            str(row.get("id", ""))
            for row in data.get(kind, [])
            if isinstance(row, dict) and row.get("id")
        }
        for kind in ("bgm", "se", "voice")
    }


def _add_problem(problems: list[dict], source: str, scene: str, node: object, field: str, message: str) -> None:
    problems.append({
        "source": source,
        "scene": scene,
        "node": node,
        "field": field,
        "message": message,
    })


def format_problem(problem: dict) -> str:
    scene = str(problem.get("scene") or "-")
    node = problem.get("node")
    where = scene if node is None else f"{scene}[{node}]"
    return f"{problem.get('source', '?')}:{where}.{problem.get('field', '?')}: {problem.get('message', '')}"


def _check_asset_pair(problems: list[dict], source: str, scene: str, node: object, field: str,
                      value: object, assets: set[tuple[str, str]] | None) -> None:
    if not (isinstance(value, list) and len(value) == 2 and all(isinstance(v, str) and v for v in value)):
        _add_problem(problems, source, scene, node, field, f"{field} 必须是 [category, id]")
        return
    if assets is not None and (value[0], value[1]) not in assets:
        _add_problem(problems, source, scene, node, field, f"{field} 资源不存在：{value[0]}/{value[1]}")


def _check_audio(problems: list[dict], source: str, scene: str, node: object, label: object,
                 value: dict, audio: dict[str, set[str]] | None) -> None:
    for kind in ("bgm", "se", "voice"):
        if kind not in value:
            continue
        cue = value[kind]
        if not isinstance(cue, str) or not cue.strip():
            _add_problem(problems, source, scene, label, kind, f"{kind} 必须是非空 id")
        elif audio is not None and cue not in audio.get(kind, set()):
            _add_problem(problems, source, scene, label, kind, f"{kind} id 不在 audio_manifest：{cue}")


def _check_effects(problems: list[dict], source: str, scene: str, label: object, node: dict) -> bool:
    found = False
    if "stat" in node:
        found = True
        if node.get("stat") not in STAT_KEYS:
            _add_problem(problems, source, scene, label, "stat", f"未知数值字段 {node.get('stat')!r}")
        delta = node.get("delta")
        if not isinstance(delta, int) or isinstance(delta, bool):
            _add_problem(problems, source, scene, label, "delta", "delta 必须是整数")
    if "money" in node:
        found = True
        value = node.get("money")
        if not isinstance(value, int) or isinstance(value, bool):
            _add_problem(problems, source, scene, label, "money", "money 必须是整数")
    if "flag" in node:
        found = True
        value = node.get("flag")
        if not isinstance(value, str) or not value.strip():
            _add_problem(problems, source, scene, label, "flag", "flag 必须是非空字符串")
    return found


def _check_condition(problems: list[dict], source: str, scene: str, label: object, field: str,
                     condition: object, depth: int = 0) -> None:
    if condition is None:
        return
    if depth > 4:
        _add_problem(problems, source, scene, label, field, "条件嵌套超过 4 层")
        return
    if not isinstance(condition, dict):
        _add_problem(problems, source, scene, label, field, "条件必须是对象")
        return
    unknown = set(condition) - CONDITION_KEYS
    if unknown:
        _add_problem(problems, source, scene, label, field, f"未知条件字段 {sorted(unknown)}")
        return
    if "all" in condition and "any" in condition:
        _add_problem(problems, source, scene, label, field, "all 与 any 不能同时出现")
        return
    if "not" in condition and len(condition) > 1:
        _add_problem(problems, source, scene, label, field, "not 不能与其他条件并列")
        return
    for key in ("all", "any"):
        if key not in condition:
            continue
        rows = condition[key]
        if not isinstance(rows, list) or not rows:
            _add_problem(problems, source, scene, label, f"{field}.{key}", "all/any 必须是非空数组")
            continue
        for index, row in enumerate(rows):
            _check_condition(problems, source, scene, label, f"{field}.{key}[{index}]", row, depth + 1)
    if "not" in condition:
        _check_condition(problems, source, scene, label, f"{field}.not", condition["not"], depth + 1)
    for key in ("flag", "not_flag"):
        if key in condition and (not isinstance(condition[key], str) or not condition[key].strip()):
            _add_problem(problems, source, scene, label, f"{field}.{key}", f"{key} 必须是非空字符串")
    for key, low, high in (("day", 1, 14), ("period", 0, 2)):
        if key in condition:
            value = condition[key]
            if not isinstance(value, int) or isinstance(value, bool) or not low <= value <= high:
                _add_problem(problems, source, scene, label, f"{field}.{key}", f"{key} 必须在 {low}..{high}")
    if "stat" in condition:
        if condition["stat"] not in STAT_KEYS:
            _add_problem(problems, source, scene, label, f"{field}.stat", f"未知 stat：{condition['stat']!r}")
        if condition.get("op", ">=") not in STAT_OPS:
            _add_problem(problems, source, scene, label, f"{field}.op", f"未知比较符：{condition.get('op')!r}")
        value = condition.get("value")
        if not isinstance(value, int) or isinstance(value, bool):
            _add_problem(problems, source, scene, label, f"{field}.value", "stat 条件缺少整数 value")
    elif "op" in condition or "value" in condition:
        _add_problem(problems, source, scene, label, field, "op/value 只能与 stat 同时出现")


def _check_once(problems: list[dict], source: str, scene: str, label: object, field: str, value: object) -> None:
    if value is not None and (not isinstance(value, str) or not value.strip()):
        _add_problem(problems, source, scene, label, field, "once 必须是非空字符串")


def _check_target(problems: list[dict], source: str, scene: str, label: object, field: str,
                  target: object, scene_nodes: dict[str, list]) -> None:
    if not isinstance(target, dict):
        _add_problem(problems, source, scene, label, field, "后继必须是对象")
        return
    target_scene = str(target.get("scene", scene) or "")
    if not target_scene:
        _add_problem(problems, source, scene, label, field, "后继场景为空")
        return
    if target_scene not in scene_nodes:
        _add_problem(problems, source, scene, label, field, f"目标场景 {target_scene} 不存在")
        return
    target_node = target.get("node", 0)
    if not isinstance(target_node, int) or isinstance(target_node, bool) or target_node < 0:
        _add_problem(problems, source, scene, label, field, f"目标节点 {target_node!r} 非法")
        return
    limit = len(scene_nodes[target_scene])
    if target_node > limit:
        _add_problem(problems, source, scene, label, field, f"目标节点 {target_node} 越界（0..{limit}）")


def validate_document(doc: dict, corpus: dict, assets: set[tuple[str, str]] | None = None,
                      audio: dict[str, set[str]] | None = None, source: str = "scenes.json") -> list[dict]:
    problems: list[dict] = []
    if not isinstance(doc, dict):
        _add_problem(problems, source, "", None, "-", "根节点必须是对象")
        return problems
    scenes = doc.get("scenes")
    maps = doc.get("maps")
    speakers = doc.get("speakers", {})
    if not isinstance(scenes, dict) or not scenes:
        _add_problem(problems, source, "", None, "scenes", "scenes 为空")
        scenes = {}
    if not isinstance(maps, dict):
        _add_problem(problems, source, "", None, "maps", "maps 必须是对象")
        maps = {}
    if not isinstance(speakers, dict):
        _add_problem(problems, source, "", None, "speakers", "speakers 必须是对象")
        speakers = {}

    known_lines: set[str] = set()
    translated: set[str] = set()
    if isinstance(corpus, dict):
        for row in corpus.get("lines", []):
            if isinstance(row, dict) and row.get("id"):
                line_id_value = str(row["id"])
                known_lines.add(line_id_value)
                if str(row.get("zh", "")).strip():
                    translated.add(line_id_value)

    for name, config in speakers.items():
        if not isinstance(config, dict):
            _add_problem(problems, source, "", None, f"speakers.{name}", "说话人配置必须是对象")
            continue
        for field in ("face", "portrait"):
            if field in config:
                _check_asset_pair(problems, source, "", None, f"speakers.{name}.{field}", config[field], assets)

    # 先收集全部场景的节点表，再校验跳转；否则前向跳转（prologue → day1_morning）
    # 会因为目标场景尚未遍历到而被误报为不存在。
    scene_nodes: dict[str, list] = {}
    for sid, scene in scenes.items():
        if isinstance(scene, dict) and scene.get("kind") == "vn" and isinstance(scene.get("nodes"), list):
            scene_nodes[str(sid)] = scene["nodes"]
        else:
            scene_nodes[str(sid)] = []
    for sid, scene in scenes.items():
        if not isinstance(scene, dict):
            _add_problem(problems, source, str(sid), None, "-", "场景必须是对象")
            continue
        kind = str(scene.get("kind", ""))
        if kind not in ("vn", "map", "day_flow"):
            _add_problem(problems, source, str(sid), None, "kind", f"未知场景类型 {kind!r}")
        if "background" in scene:
            _check_asset_pair(problems, source, str(sid), None, "background", scene["background"], assets)
        if kind == "day_flow":
            scene_nodes[str(sid)] = []
            flow = scene.get("flow")
            if not isinstance(flow, dict) or not isinstance(flow.get("blocks"), list):
                _add_problem(problems, source, str(sid), None, "flow", "day_flow 缺少 blocks")
                continue
            blocks = flow["blocks"]
            limit = len(blocks)
            for position, block in enumerate(blocks):
                if not isinstance(block, dict):
                    _add_problem(problems, source, str(sid), position, "flow.block", "日程块必须是对象")
                    continue
                for op in block.get("ops", []):
                    if not isinstance(op, dict):
                        continue
                    if op.get("op") == "event" and str(op.get("scene", "")) not in scenes:
                        _add_problem(problems, source, str(sid), position, "flow.event",
                                     f"事件场景不存在：{op.get('scene')}")
                    if op.get("op") == "unsupported":
                        _add_problem(problems, source, str(sid), position, "flow.unsupported",
                                     f"未支持日程调用 {op.get('call')} @ {op.get('addr')}")
                target = block.get("next")
                if target is not None and (not isinstance(target, int) or not 0 <= target <= limit):
                    _add_problem(problems, source, str(sid), position, "flow.next", f"后继越界：{target}")
                branch = block.get("branch")
                if isinstance(branch, dict):
                    for key in ("when_true", "when_false"):
                        value = branch.get(key)
                        if not isinstance(value, int) or not 0 <= value <= limit:
                            _add_problem(problems, source, str(sid), position, f"flow.{key}",
                                         f"分支目标越界：{value}")
            raw_subflows = scene.get("subflows", {})
            if not isinstance(raw_subflows, dict):
                _add_problem(problems, source, str(sid), None, "subflows", "subflows 必须是对象")
                continue
            for sub_id, subflow in raw_subflows.items():
                field_prefix = f"subflows.{sub_id}"
                if not isinstance(subflow, dict) or not isinstance(subflow.get("blocks"), list):
                    _add_problem(problems, source, str(sid), None, field_prefix, "子流程缺少 blocks")
                    continue
                if subflow.get("returns") is not True:
                    _add_problem(problems, source, str(sid), None, field_prefix, "子流程必须标记 returns=true")
                sub_blocks = subflow["blocks"]
                sub_limit = len(sub_blocks)
                for sub_position, sub_block in enumerate(sub_blocks):
                    if not isinstance(sub_block, dict):
                        _add_problem(problems, source, str(sid), sub_position, f"{field_prefix}.block",
                                     "子流程块必须是对象")
                        continue
                    for op in sub_block.get("ops", []):
                        if not isinstance(op, dict):
                            continue
                        if op.get("op") == "event" and str(op.get("scene", "")) not in scenes:
                            _add_problem(problems, source, str(sid), sub_position, f"{field_prefix}.event",
                                         f"事件场景不存在：{op.get('scene')}")
                        if op.get("op") == "unsupported":
                            _add_problem(problems, source, str(sid), sub_position, f"{field_prefix}.unsupported",
                                         f"未支持子流程调用 {op.get('call')} @ {op.get('addr')}")
                    sub_target = sub_block.get("next")
                    if sub_target is not None and (not isinstance(sub_target, int) or not 0 <= sub_target <= sub_limit):
                        _add_problem(problems, source, str(sid), sub_position, f"{field_prefix}.next",
                                     f"后继越界：{sub_target}")
                    sub_branch = sub_block.get("branch")
                    if isinstance(sub_branch, dict):
                        for key in ("when_true", "when_false"):
                            value = sub_branch.get(key)
                            if not isinstance(value, int) or not 0 <= value <= sub_limit:
                                _add_problem(problems, source, str(sid), sub_position, f"{field_prefix}.{key}",
                                             f"分支目标越界：{value}")
            continue
        if kind == "map":
            scene_nodes[str(sid)] = []
            map_id = scene.get("map")
            if not isinstance(map_id, str) or not map_id.strip():
                _add_problem(problems, source, str(sid), None, "map", "map 场景缺少 map id")
            elif map_id not in maps:
                _add_problem(problems, source, str(sid), None, "map", f"地图 {map_id} 不存在")
            continue
        nodes = scene.get("nodes")
        if not isinstance(nodes, list):
            _add_problem(problems, source, str(sid), None, "nodes", "nodes 必须是数组")
            nodes = []
        scene_nodes[str(sid)] = nodes
        seen_ids: set[str] = set()
        for i, node in enumerate(nodes):
            if not isinstance(node, dict):
                _add_problem(problems, source, str(sid), i, "-", "节点必须是对象")
                continue
            label: object = i
            node_id = node.get("id")
            if node_id is not None:
                if not isinstance(node_id, str) or not node_id.strip():
                    _add_problem(problems, source, str(sid), i, "id", "节点 id 必须是非空字符串")
                elif node_id in seen_ids:
                    _add_problem(problems, source, str(sid), i, "id", f"节点 id 重复：{node_id}")
                else:
                    seen_ids.add(node_id)
                    label = node_id
            ntype = str(node.get("type", ""))
            if ntype not in NODE_TYPES:
                _add_problem(problems, source, str(sid), label, "type", f"未知节点类型 {ntype!r}")
                continue
            if node.get("resource") == "unresolved_select_target":
                _add_problem(problems, source, str(sid), label, "resource",
                             "Select 目标仍未解析；最终树不允许 unresolved_select_target")
            if node.get("resolution") == "unknown":
                _add_problem(problems, source, str(sid), label, "resolution",
                             f"资源仍未解析：{node.get('resource')} index={node.get('index')} {node.get('reason', '')}")
            if "condition" in node and ntype != "branch":
                _check_condition(problems, source, str(sid), label, "condition", node["condition"])
            if "once" in node:
                _check_once(problems, source, str(sid), label, "once", node["once"])
            speaker = node.get("speaker")
            if speaker not in (None, "") and (not isinstance(speaker, str) or speaker not in speakers):
                _add_problem(problems, source, str(sid), label, "speaker", f"说话人 {speaker!r} 未注册")
            for field in ("background", "cg", "portrait", "face"):
                if field in node:
                    _check_asset_pair(problems, source, str(sid), label, field, node[field], assets)
            _check_audio(problems, source, str(sid), label, label, node, audio)
            if ntype == "say":
                line = node.get("line")
                text = node.get("text")
                if line is None and not (isinstance(text, str) and text.strip()):
                    _add_problem(problems, source, str(sid), label, "line", "say 缺少 line 或 text")
                if line is not None:
                    if not isinstance(line, str) or not line.strip():
                        _add_problem(problems, source, str(sid), label, "line", "line 必须是非空字符串")
                    elif known_lines and line not in known_lines:
                        _add_problem(problems, source, str(sid), label, "line", f"台词 {line} 不在语料")
                if text is not None and not isinstance(text, str):
                    _add_problem(problems, source, str(sid), label, "text", "text 必须是字符串")
            elif ntype == "choice":
                options = node.get("options")
                if not isinstance(options, list) or not options:
                    _add_problem(problems, source, str(sid), label, "options", "choice 至少需要一个选项")
                else:
                    seen_options: set[str] = set()
                    for oi, option in enumerate(options):
                        if not isinstance(option, dict):
                            _add_problem(problems, source, str(sid), label, f"options[{oi}]", "选项必须是对象")
                            continue
                        option_id = option.get("id")
                        option_label: object = oi
                        if option_id is not None:
                            if not isinstance(option_id, str) or not option_id.strip():
                                _add_problem(problems, source, str(sid), label, f"options[{oi}].id", "选项 id 必须是非空字符串")
                            elif option_id in seen_options:
                                _add_problem(problems, source, str(sid), label, f"options[{oi}].id", f"选项 id 重复：{option_id}")
                            else:
                                seen_options.add(option_id)
                                option_label = option_id
                        if not isinstance(option.get("text"), str) or not option["text"].strip():
                            _add_problem(problems, source, str(sid), label, f"options.{option_label}.text", "选项文本为空")
                        if "condition" in option:
                            _check_condition(problems, source, str(sid), label,
                                             f"options.{option_label}.condition", option["condition"])
                        if "once" in option:
                            _check_once(problems, source, str(sid), label,
                                        f"options.{option_label}.once", option["once"])
                        _check_effects(problems, source, str(sid), label, option)
                        if "scene" not in option and "node" not in option:
                            _add_problem(problems, source, str(sid), label, f"options.{option_label}", "缺少 scene/node 后继")
                        else:
                            _check_target(problems, source, str(sid), label, f"options.{option_label}.scene", option, scene_nodes)
            elif ntype == "jump":
                target_scene = node.get("scene")
                if not isinstance(target_scene, str) or not target_scene.strip():
                    _add_problem(problems, source, str(sid), label, "scene", "jump.scene 为空")
                else:
                    _check_target(problems, source, str(sid), label, "scene", node, scene_nodes)
            elif ntype == "branch":
                if not isinstance(node.get("condition"), dict):
                    _add_problem(problems, source, str(sid), label, "condition", "branch 缺少 VM 条件")
                for key in ("when_true", "when_false"):
                    value = node.get(key)
                    if not isinstance(value, int) or isinstance(value, bool) or not 0 <= value <= len(nodes):
                        _add_problem(problems, source, str(sid), label, key, f"branch 目标非法：{value!r}")
            elif ntype == "set":
                if not _check_effects(problems, source, str(sid), label, node):
                    _add_problem(problems, source, str(sid), label, "effects", "set 没有 stat/money/flag 效果")
            elif ntype == "flag":
                flag = node.get("flag")
                if not isinstance(flag, str) or not flag.strip():
                    _add_problem(problems, source, str(sid), label, "flag", "flag 必须是非空字符串")
            elif ntype == "minigame":
                mode = node.get("mode")
                if mode not in MINIGAME_MODES:
                    _add_problem(problems, source, str(sid), label, "mode", f"小游戏模式非法：{mode!r}")
                level = node.get("level")
                if not isinstance(level, int) or isinstance(level, bool) or not 1 <= level <= 20:
                    _add_problem(problems, source, str(sid), label, "level", f"小游戏等级越界：{level!r}")
                win = node.get("on_win")
                if not isinstance(win, dict):
                    _add_problem(problems, source, str(sid), label, "on_win", "缺少 on_win 后继")
                else:
                    _check_target(problems, source, str(sid), label, "on_win.scene", win, scene_nodes)
            elif ntype == "map":
                map_id = node.get("map")
                if not isinstance(map_id, str) or not map_id.strip():
                    _add_problem(problems, source, str(sid), label, "map", "map 节点缺少 map id")
                elif map_id not in maps:
                    _add_problem(problems, source, str(sid), label, "map", f"地图 {map_id} 不存在")
            elif ntype == "end":
                if not any(isinstance(node.get(key), str) and node[key].strip() for key in ("title", "text")):
                    _add_problem(problems, source, str(sid), label, "end", "end 缺少 title/text")

    for mid, map_data in maps.items():
        if not isinstance(map_data, dict):
            _add_problem(problems, source, f"map:{mid}", None, "-", "地图必须是对象")
            continue
        if "title" in map_data and not isinstance(map_data["title"], str):
            _add_problem(problems, source, f"map:{mid}", None, "title", "地图标题必须是字符串")
        if "background" in map_data:
            _check_asset_pair(problems, source, f"map:{mid}", None, "background", map_data["background"], assets)
        locations = map_data.get("locations")
        if not isinstance(locations, list) or not locations:
            _add_problem(problems, source, f"map:{mid}", None, "locations", "地图至少需要一个地点")
            continue
        seen_locations: set[str] = set()
        for li, location in enumerate(locations):
            if not isinstance(location, dict):
                _add_problem(problems, source, f"map:{mid}", li, "-", "地点必须是对象")
                continue
            location_id = location.get("id")
            if not isinstance(location_id, str) or not location_id.strip():
                _add_problem(problems, source, f"map:{mid}", li, "id", "地点 id 必须是非空字符串")
            elif location_id in seen_locations:
                _add_problem(problems, source, f"map:{mid}", li, "id", f"地点 id 重复：{location_id}")
            else:
                seen_locations.add(location_id)
            if not isinstance(location.get("name"), str) or not location["name"].strip():
                _add_problem(problems, source, f"map:{mid}", li, "name", "地点缺少译稿名称")
            pos = location.get("pos")
            if not (isinstance(pos, list) and len(pos) == 2 and all(
                    isinstance(v, (int, float)) and not isinstance(v, bool) and 0.0 <= float(v) <= 1.0 for v in pos)):
                _add_problem(problems, source, f"map:{mid}", li, "pos", "坐标必须是两个 0..1 数字")
            anchor = location.get("anchor")
            if anchor is not None:
                if not (isinstance(anchor, list) and len(anchor) == 2 and all(
                        isinstance(v, (int, float)) and not isinstance(v, bool) and 0.0 <= float(v) <= 1.0 for v in anchor)):
                    _add_problem(problems, source, f"map:{mid}", li, "anchor", "锚点必须是两个 0..1 数字")
                if location.get("side") not in ("above", "below", "center"):
                    _add_problem(problems, source, f"map:{mid}", li, "side", "锚点方向非法")
            location_scene = location.get("scene")
            if location_scene is None:
                if not isinstance(location.get("reason"), str) or not location["reason"].strip():
                    _add_problem(problems, source, f"map:{mid}", li, "reason", "未开放地点缺少原因")
            elif not isinstance(location_scene, str) or location_scene not in scenes:
                _add_problem(problems, source, f"map:{mid}", li, "scene", f"地点场景 {location_scene!r} 不存在")
            if "requires" in location:
                _check_condition(problems, source, f"map:{mid}", li, "requires", location["requires"])

    ui = doc.get("ui", {})
    if not isinstance(ui, dict):
        _add_problem(problems, source, "", None, "ui", "ui 必须是对象")
    else:
        periods = ui.get("periods", [])
        if not isinstance(periods, list) or len(periods) != 3 or any(not str(period).strip() for period in periods):
            _add_problem(problems, source, "", None, "ui.periods", "UI 时段未从译稿派生")
        ui_locations = ui.get("locations", {})
        if not isinstance(ui_locations, dict) or not ui_locations:
            _add_problem(problems, source, "", None, "ui.locations", "UI 地点表为空")
        else:
            for location_id, name in ui_locations.items():
                if not str(name).strip():
                    _add_problem(problems, source, "", None, f"ui.locations.{location_id}", "UI 地点名未从译稿派生")

    start = doc.get("start")
    if not isinstance(start, str) or start not in scenes:
        _add_problem(problems, source, "", None, "start", f"起始场景 {start!r} 不存在")

    used: set[str] = set()
    for scene in scenes.values():
        if not isinstance(scene, dict) or scene.get("kind") != "vn":
            continue
        for node in scene.get("nodes", []):
            if isinstance(node, dict) and node.get("type") == "say" and node.get("line"):
                used.add(str(node["line"]))
    missing = sorted(translated - used)
    if missing:
        _add_problem(problems, source, "", None, "text", f"译稿未进入运行时场景 {len(missing)} 条：{missing[:5]}")

    for sid, scene in scenes.items():
        if not isinstance(scene, dict) or scene.get("kind") != "vn":
            continue
        if scene.get("entry") == "title":
            continue
        if not _has_exit(scenes, scene_nodes, str(sid)):
            _add_problem(problems, source, str(sid), None, "nodes", "从入口没有可达的终点或活动出口")
    cycle = _find_unconditional_cycle(scene_nodes)
    if cycle:
        path = " -> ".join(f"{sid}[{idx}]" for sid, idx in cycle)
        _add_problem(problems, source, "", None, "type", f"无输入控制流环：{path}")
    return problems


def _scene_edges(scenes: dict, scene_nodes: dict[str, list], sid: str, idx: int) -> list[tuple[str, int]]:
    nodes = scene_nodes.get(sid, [])
    if idx < 0 or idx >= len(nodes):
        return []
    node = nodes[idx]
    if not isinstance(node, dict):
        return []
    ntype = str(node.get("type", ""))
    if ntype in ("set", "flag", "say", "vm"):
        return [(sid, idx + 1)]
    if ntype == "jump":
        return [(str(node.get("scene", sid)), int(node.get("node", 0)))]
    if ntype == "branch":
        return [(sid, int(node.get("when_true", 0))), (sid, int(node.get("when_false", 0)))]
    if ntype == "choice":
        edges = []
        for option in node.get("options", []):
            if isinstance(option, dict):
                edges.append((str(option.get("scene", sid)), int(option.get("node", 0))))
        return edges
    if ntype == "minigame":
        win = node.get("on_win", {})
        if isinstance(win, dict):
            return [(str(win.get("scene", sid)), int(win.get("node", 0)))]
    return []


def _has_exit(scenes: dict, scene_nodes: dict[str, list], start_sid: str) -> bool:
    start = scenes.get(start_sid)
    if not isinstance(start, dict):
        return False
    if start.get("kind") == "map":
        return True
    seen: set[tuple[str, int]] = set()
    stack: list[tuple[str, int]] = [(start_sid, 0)]
    while stack:
        sid, idx = stack.pop()
        scene = scenes.get(sid)
        if not isinstance(scene, dict):
            continue
        if sid != start_sid and scene.get("kind") == "map":
            return True
        nodes = scene_nodes.get(sid)
        if nodes is None:
            continue
        if idx >= len(nodes):
            return True
        key = (sid, idx)
        if key in seen:
            continue
        seen.add(key)
        node = nodes[idx]
        if not isinstance(node, dict):
            continue
        ntype = str(node.get("type", ""))
        if ntype in ("end", "map"):
            return True
        for nxt in _scene_edges(scenes, scene_nodes, sid, idx):
            stack.append(nxt)
    return False


def _find_unconditional_cycle(scene_nodes: dict[str, list]) -> list[tuple[str, int]] | None:
    graph: dict[tuple[str, int], list[tuple[str, int]]] = {}
    for sid, nodes in scene_nodes.items():
        for i, node in enumerate(nodes):
            if not isinstance(node, dict):
                continue
            ntype = str(node.get("type", ""))
            nexts: list[tuple[str, int]] = []
            if ntype in ("set", "flag", "vm"):
                nexts = [(sid, i + 1)]
            elif ntype == "jump":
                nexts = [(str(node.get("scene", sid)), int(node.get("node", 0)))]
            elif ntype == "branch":
                # Conditional edge: an input is required, so it cannot take
                # part in an unconditional cycle.
                nexts = []
            graph[(sid, i)] = [
                nxt for nxt in nexts
                if nxt[0] in scene_nodes and 0 <= nxt[1] < len(scene_nodes[nxt[0]])
            ]
    color: dict[tuple[str, int], int] = {}
    for root in graph:
        if color.get(root, 0) != 0:
            continue
        stack: list[tuple[tuple[str, int], int]] = [(root, 0)]
        path: list[tuple[str, int]] = []
        path_index: dict[tuple[str, int], int] = {}
        while stack:
            key, edge_index = stack[-1]
            if edge_index == 0:
                color[key] = 1
                path_index[key] = len(path)
                path.append(key)
            neighbors = graph.get(key, [])
            if edge_index < len(neighbors):
                stack[-1] = (key, edge_index + 1)
                nxt = neighbors[edge_index]
                state = color.get(nxt, 0)
                if state == 1:
                    return path[path_index[nxt]:] + [nxt]
                if state == 0:
                    stack.append((nxt, 0))
            else:
                color[key] = 2
                stack.pop()
                path.pop()
                path_index.pop(key, None)
    return None


def _reachable_from_start(scenes: dict, maps: dict, scene_nodes: dict[str, list], start: object) -> set[str]:
    reachable: set[str] = set()
    if not isinstance(start, str) or start not in scenes:
        return reachable
    seen: set[tuple[str, int]] = set()
    stack: list[tuple[str, int]] = [(start, 0)]
    while stack:
        sid, idx = stack.pop()
        if sid not in scenes:
            continue
        reachable.add(sid)
        key = (sid, idx)
        if key in seen:
            continue
        seen.add(key)
        scene = scenes[sid]
        if not isinstance(scene, dict):
            continue
        if scene.get("kind") == "map":
            map_data = maps.get(str(scene.get("map", "")), {})
            if isinstance(map_data, dict):
                for location in map_data.get("locations", []):
                    if isinstance(location, dict) and isinstance(location.get("scene"), str):
                        stack.append((location["scene"], 0))
            continue
        nodes = scene_nodes.get(sid, [])
        if idx >= len(nodes):
            continue
        for nxt in _scene_edges(scenes, scene_nodes, sid, idx):
            stack.append(nxt)
    return reachable


def build_coverage(doc: dict, corpus: dict, problems: list[dict], doc_hash: str) -> dict:
    scenes = doc.get("scenes", {}) if isinstance(doc, dict) else {}
    maps = doc.get("maps", {}) if isinstance(doc, dict) else {}
    if not isinstance(scenes, dict):
        scenes = {}
    if not isinstance(maps, dict):
        maps = {}
    scene_nodes = {
        str(sid): (scene.get("nodes", []) if isinstance(scene, dict) and scene.get("kind") == "vn" else [])
        for sid, scene in scenes.items()
    }
    reachable = _reachable_from_start(scenes, maps, scene_nodes, doc.get("start") if isinstance(doc, dict) else None)
    rows = []
    kind_totals: Counter = Counter()
    for sid in sorted(scenes):
        scene = scenes[sid]
        if not isinstance(scene, dict):
            continue
        nodes = scene_nodes.get(str(sid), [])
        kinds = Counter(str(node.get("type", "")) for node in nodes if isinstance(node, dict))
        kind_totals.update(kinds)
        rows.append({
            "id": str(sid),
            "kind": scene.get("kind", ""),
            "title": scene.get("title", ""),
            "entry": "title" if scene.get("entry") == "title" else ("start" if sid == doc.get("start") else "referenced"),
            "nodes": len(nodes),
            "say": kinds.get("say", 0),
            "choice": kinds.get("choice", 0),
            "minigame": kinds.get("minigame", 0),
            "end": kinds.get("end", 0),
            "reachable_from_start": str(sid) in reachable,
            "has_exit": _has_exit(scenes, scene_nodes, str(sid)) if scene.get("kind") == "vn" else True,
        })
    map_rows = []
    for mid in sorted(maps):
        map_data = maps[mid]
        if not isinstance(map_data, dict):
            continue
        locations = map_data.get("locations", [])
        enabled = [loc for loc in locations if isinstance(loc, dict) and loc.get("scene")]
        blocked = [loc for loc in locations if isinstance(loc, dict) and not loc.get("scene")]
        map_rows.append({
            "id": str(mid),
            "title": map_data.get("title", ""),
            "locations": len(locations),
            "enabled": len(enabled),
            "blocked": len(blocked),
            "blocked_locations": [
                {"id": loc.get("id", ""), "reason": loc.get("reason", "")}
                for loc in blocked
            ],
        })
    corpus_total = 0
    translated = 0
    if isinstance(corpus, dict):
        lines = corpus.get("lines", [])
        corpus_total = len(lines)
        translated = sum(1 for row in lines if isinstance(row, dict) and str(row.get("zh", "")).strip())
    say_total = sum(row["say"] for row in rows)
    archive_say = next((row["say"] for row in rows if row["id"] == "script_archive"), 0)
    return {
        "format": 1,
        "content_version": int(doc.get("content_version", 0)) if isinstance(doc, dict) else 0,
        "source": {
            "scenes": "port/data/scenes.json",
            "corpus": "port/data/script_corpus.json",
            "assets": "port/assets/manifest.json",
            "audio": "port/data/audio_manifest.json",
        },
        "scenes_sha256": doc_hash,
        "totals": {
            "scenes": len(rows),
            "maps": len(map_rows),
            "nodes": sum(row["nodes"] for row in rows),
            "say": say_total,
            "archive_say": archive_say,
            "choice": kind_totals.get("choice", 0),
            "minigame": kind_totals.get("minigame", 0),
            "end": kind_totals.get("end", 0),
        },
        "text": {
            "corpus_lines": corpus_total,
            "translated": translated,
            "runtime_say": say_total,
            "archive_say": archive_say,
        },
        "scenes": rows,
        "maps": map_rows,
        "problems": problems,
    }


def serialize(doc: dict) -> str:
    return json.dumps(doc, ensure_ascii=False, indent=2) + "\n"


def _resolve(path: Path) -> Path:
    return path if path.is_absolute() else ROOT / path


def _write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


def main() -> int:
    parser = argparse.ArgumentParser(description="编译并静态校验 scenes.json")
    parser.add_argument("--out", type=Path, default=OUT, help="输出 scenes.json（默认 port/data/scenes.json）")
    parser.add_argument("--check", action="store_true", help="只编译与校验，不写 scenes.json")
    parser.add_argument("--verify", action="store_true", help="生成并写入 scenes.json")
    parser.add_argument("--report", type=Path, default=REPORT, help="内容覆盖报告路径")
    parser.add_argument("--no-report", action="store_true", help="不写覆盖报告")
    args = parser.parse_args()
    if args.check and args.verify:
        parser.error("--check 与 --verify 不能同时使用")

    corpus = json.loads(CORPUS.read_text(encoding="utf-8"))
    extra = load_extra()
    doc = build(corpus, extra)
    text = serialize(doc)
    digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
    out = _resolve(args.out)
    source = out.relative_to(ROOT).as_posix() if out.is_relative_to(ROOT) else str(out)
    problems = validate_document(doc, corpus, load_asset_index(), load_audio_index(), source=source)
    coverage = build_coverage(doc, corpus, problems, digest)
    report_path = _resolve(args.report)
    if not args.no_report:
        _write_text(report_path, json.dumps(coverage, ensure_ascii=False, indent=2) + "\n")

    say_count = sum(1 for scene in doc["scenes"].values() if scene["kind"] == "vn"
                    for node in scene["nodes"] if node["type"] == "say")
    archive_count = sum(1 for node in doc["scenes"]["script_archive"]["nodes"] if node["type"] == "say")
    print(f"scenes={len(doc['scenes'])} content_version={doc['content_version']} say={say_count} archive={archive_count} maps={len(doc['maps'])}")
    print(f"ui.periods={doc['ui']['periods']} ui.locations={doc['ui']['locations']}")
    unresolved_targets = sum(1 for scene in doc["scenes"].values()
                             for node in scene.get("nodes", [])
                             if node.get("resource") == "unresolved_select_target")
    unknown_resources = sum(1 for scene in doc["scenes"].values()
                            for node in scene.get("nodes", [])
                            if node.get("resolution") == "unknown")
    print(f"sha256={digest} problems={len(problems)} "
          f"unresolved_select_target={unresolved_targets} unknown_resources={unknown_resources}")
    if problems:
        for problem in problems:
            print(f"[content] {format_problem(problem)}", file=sys.stderr)
        print(f"CONTENT_CHECK_FAILED problems={len(problems)}", file=sys.stderr)
        return 1
    existing = out.exists() and out.read_text(encoding="utf-8") == text
    if args.check:
        print(f"check-only {out} matches_existing={existing}")
        print("BUILD_SCENES_CHECK_OK")
    else:
        _write_text(out, text)
        print(f"wrote {out} ({len(text.encode('utf-8'))} bytes) unchanged={existing}")
        if args.verify:
            print("BUILD_SCENES_OK")
    if not args.no_report:
        print(f"report {report_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
