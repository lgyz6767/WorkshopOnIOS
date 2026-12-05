#!/usr/bin/env python3
"""把 dylib 塞进未签名 IPA（参考 insert_dylib / Sideloadly 的注入思路，用 LIEF 改写 Mach-O）。

用法：
  python3 inject.py -i in.ipa -o out.ipa -d /path/liquidass.dylib [-d another.dylib ...] [--shim libsubstrateShim.dylib]

做的事：
  1. 解包 Payload/*.app；
  2. dylib 拷到 .app/Frameworks/，fat 二进制按 arm64 瘦身；
  3. 在主可执行文件上追加 LC_LOAD_DYLIB（@executable_path/Frameworks/<name>），顺序与 -d 一致；
  4. 顺手删掉 LC_CODE_SIGNATURE（未签名包改完必须重签，ldid / TrollStore / AppSync 负责）；
  5. 重新打包成 ipa。
"""
import argparse, os, shutil, subprocess, sys, tempfile, zipfile

try:
    import lief
except ImportError:
    sys.exit("需要 LIEF：pip install lief")


def thin_arm64(src, dst):
    """把通用二进制裁成 arm64；单架构直接复制。"""
    fat = lief.MachO.parse(src)
    if len(fat) == 1:
        shutil.copy2(src, dst)
        return
    for b in fat:
        if b.header.cpu_type == lief.MachO.Header.CPU_TYPE.ARM64 and b.header.cpu_subtype == 0:
            b.write(dst)
            return
    shutil.copy2(src, dst)


def patch_executable(path, frameworks):
    fat = lief.MachO.parse(path)
    changed = 0
    for binary in fat:
        for name in frameworks:
            wanted = f"@executable_path/Frameworks/{name}"
            if any(l.name == wanted for l in binary.libraries):
                continue
            binary.add_library(wanted)
            changed += 1
        for cmd in list(binary.commands):
            if cmd.command == lief.MachO.LoadCommand.TYPE.CODE_SIGNATURE:
                binary.remove(cmd)
        binary.write(path)
    return changed


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-i", "--input", required=True)
    ap.add_argument("-o", "--output", required=True)
    ap.add_argument("-d", "--dylib", action="append", default=[])
    ap.add_argument("--shim", help="可选：substrate 兼容层 dylib，会插在 -d 之前加载")
    args = ap.parse_args()

    work = tempfile.mkdtemp(prefix="inject-")
    with zipfile.ZipFile(args.input) as z:
        z.extractall(work)

    apps = [os.path.join(dp, d) for dp, dn, _ in os.walk(os.path.join(work, "Payload")) for d in dn if d.endswith(".app")]
    if not apps:
        sys.exit("IPA 里没有 Payload/*.app")
    app = apps[0]
    exe = os.path.join(app, os.path.basename(app)[:-4])
    if not os.path.exists(exe):
        sys.exit(f"找不到可执行文件 {exe}")

    frameworks_dir = os.path.join(app, "Frameworks")
    os.makedirs(frameworks_dir, exist_ok=True)

    load_order = []
    if args.shim:
        name = os.path.basename(args.shim)
        thin_arm64(args.shim, os.path.join(frameworks_dir, name))
        load_order.append(name)
    for path in args.dylib:
        name = os.path.basename(path)
        thin_arm64(path, os.path.join(frameworks_dir, name))
        load_order.append(name)

    added = patch_executable(exe, load_order)
    if not added:
        sys.exit("没有新增任何 LC_LOAD_DYLIB，注入失败")

    # 保留可执行权限
    os.chmod(exe, 0o755)

    if os.path.exists(args.output):
        os.remove(args.output)
    root = work
    with zipfile.ZipFile(args.output, "w", zipfile.ZIP_DEFLATED) as z:
        for base, _, files in os.walk(root):
            for f in files:
                full = os.path.join(base, f)
                z.write(full, os.path.relpath(full, root))
    shutil.rmtree(work, ignore_errors=True)
    print(f"OK  {args.output}")
    print("load commands:", ", ".join(f"@executable_path/Frameworks/{n}" for n in load_order))


if __name__ == "__main__":
    main()
