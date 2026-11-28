# -*- mode: python ; coding: utf-8 -*-
# 构建：python -m PyInstaller --noconfirm --distpath local/dist --workpath local/pyi patcher/patcher.spec
a = Analysis(
    ["patcher.py"],
    pathex=[],
    binaries=[],
    datas=[],
    hiddenimports=[],
    hookspath=[],
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
)
pyz = PYZ(a.pure)
exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name="Chobits-GBA-Patcher",
    debug=False,
    strip=False,
    upx=False,
    console=False,
)
