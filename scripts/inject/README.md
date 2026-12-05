# liquidass 注入

`inject.py` 把 dylib 直接塞进未签名 IPA（LC_LOAD_DYLIB 注入，和 insert_dylib / Sideloadly 的思路一致）。

本目录**不包含** liquidass 的二进制：它按 CC BY-NC 4.0 分发，请自行从设备上的 deb 取用：

```bash
# 设备或本地 deb：/var/jb/Library/MobileSubstrate/DynamicLibraries/liquidass.dylib
python3 scripts/inject/inject.py \
  -i build/WorkshopOnIOS.ipa \
  -o build/WorkshopOnIOS-liquidass.ipa \
  -d /path/to/liquidass.dylib \
  --shim scripts/inject/libsubstrateShim.dylib
```

`libsubstrateShim.dylib` 是本项目自带的兼容层（Apache-2.0），只实现 liquidass 唯一依赖的外部符号
`MSHookMessageEx`，避免在 app 里打包整套 CydiaSubstrate。它是用 iPhoneOS SDK 交叉编译的 arm64 切片，
源码见同目录 `MSHookMessageEx.m`，重编命令：

```bash
SDK=/path/to/iPhoneOS15.6.sdk
clang -target arm64-apple-ios15.0 -fobjc-arc -isysroot "$SDK" -c MSHookMessageEx.m -o shim.o
ld64.lld -dylib -arch arm64 -platform_version ios 15.0 15.0 \
  -install_name @executable_path/Frameworks/libsubstrateShim.dylib \
  -syslibroot "$SDK" -o libsubstrateShim.dylib shim.o -framework Foundation -lobjc -lSystem
```

注入后必须整体重签（AppSync / TrollStore / 自签工具会给 .app 与 Frameworks 下所有二进制签名）。
