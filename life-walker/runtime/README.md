# UrhoXRuntime（Windows 64 位）

本目录是生命行者离线本地运行所需的引擎运行时，来源于官方 UrhoX Runtime 安装包：

- 版本：`20261016-1025-f1b5fc6`（见 `build.json`）
- 官方下载：https://urhox-demo-platform.spark.xd.com/runtime/windows/latest/UrhoXRuntime.zip
- 用途：配合项目根目录的 `Play.bat` 直接离线启动游戏（`scripts/` 下的 Lua 脚本不需要编译）

## 文件说明

- `UrhoXRuntime.exe`：运行时主程序
- `shaderc.dll` / `d3dcompiler_47.dll`：着色器编译与 DirectX 运行库
- `Autoload/`：引擎内置资源包（Data/CoreData/Res）
- `Res/shadercache_runtime/`：预编译着色器缓存
- `install-urhox-runtime.py`：官方安装脚本（macOS / Linux 可用它安装对应平台运行时）

## 运行

双击项目根目录的 `Play.bat`，或在命令行：

```bat
cd /d "<项目根>\runtime"
UrhoXRuntime.exe main.lua "-tapcode_dir=<项目根>" -tool_mode -x 1280 -y 720
```
