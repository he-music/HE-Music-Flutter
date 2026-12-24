"""Select a Flutter device before preparing its platform's MPV libraries."""

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path


PLATFORMS = {"android": "android", "ios": "ios", "darwin": "macos"}


def choose_device(devices, platform, device_id):
    candidates = []
    for device in devices:
        target = PLATFORMS.get(device["targetPlatform"].partition("-")[0])
        if device["isSupported"] and target and (not platform or platform == target):
            candidates.append((device, target))

    if device_id:
        for device, target in candidates:
            if device["id"] == device_id:
                return device, target
        raise ValueError(f"未找到适用于 {platform or '本项目'} 的设备：{device_id}")
    if not candidates:
        raise ValueError(f"未找到可用的 {platform or 'Android / iOS / macOS'} 设备。")
    if len(candidates) == 1:
        return candidates[0]

    print("可用设备：", file=sys.stderr)
    for index, (device, target) in enumerate(candidates, start=1):
        print(f"  {index}. {device['name']} ({target}, {device['id']})", file=sys.stderr)
    if not sys.stdin.isatty():
        raise ValueError("当前终端无法交互，请使用 DEVICE=设备ID 指定设备。")

    while True:
        choice = input("请选择设备编号（q 退出）：").strip().lower()
        if choice == "q":
            return None
        for index, candidate in enumerate(candidates, start=1):
            if choice == str(index):
                return candidate
        print("无效的设备编号，请重试。", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--flutter", default="flutter")
    parser.add_argument("--platform", choices=("", *PLATFORMS.values()), default="")
    parser.add_argument("--device", default="")
    parser.add_argument("flutter_args", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.flutter_args[:1] == ["--"]:
        args.flutter_args.pop(0)

    try:
        result = subprocess.run(
            [args.flutter, "devices", "--machine"],
            check=True,
            stdout=subprocess.PIPE,
            text=True,
        )
        selection = choose_device(json.loads(result.stdout), args.platform, args.device)
        if selection is None:
            return 0

        device, target = selection
        prepare_mpv = Path(__file__).with_name("prepare_mpv.py")
        subprocess.run([sys.executable, str(prepare_mpv), target], check=True)
        os.execvp(
            args.flutter, [args.flutter, "run", "-d", device["id"], *args.flutter_args]
        )
    except subprocess.CalledProcessError as error:
        return error.returncode if error.returncode > 0 else 128 - error.returncode
    except (EOFError, KeyboardInterrupt):
        print("\n已取消启动。", file=sys.stderr)
        return 1
    except (OSError, ValueError) as error:
        print(f"run_app: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
