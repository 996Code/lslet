#!/usr/bin/env bash
# 用本机自签名证书给 Debug 包重新签名。
#
# 为什么需要：辅助功能（TCC）授权按「代码签名需求」登记。xcodebuild 默认
# ad-hoc 签名，每次编译字节一变，TCC 就认为换了个程序，授权立即失效 ——
# 表现为「系统设置里明明勾了 Islet，AXIsProcessTrusted() 还是 false」，
# 并且每次启动都重新弹一次授权请求。
#
# 固定证书后，重编译不改变 designated requirement，授权一次长期有效。
#
# 证书准备（只做一次，已在本机完成）：
#   openssl req -x509 -newkey rsa:2048 -keyout key.pem -out cert.pem -days 3650 -nodes \
#     -subj "/CN=Islet Local Dev 2/O=Islet" \
#     -addext "keyUsage=critical,digitalSignature" \
#     -addext "extendedKeyUsage=critical,codeSigning" \
#     -addext "basicConstraints=critical,CA:false"
#   openssl pkcs12 -export -inkey key.pem -in cert.pem -out islet.p12 -passout pass:islet -name "Islet Local Dev 2"
#   security import islet.p12 -k ~/Library/Keychains/login.keychain-db -P islet -T /usr/bin/codesign
#   security add-trusted-cert -r trustRoot -k ~/Library/Keychains/login.keychain-db cert.pem
set -euo pipefail

IDENTITY="${ISLET_SIGN_IDENTITY:-Islet Local Dev 2}"
APP="${1:-build/Build/Products/Debug/Islet.app}"

if codesign -dv --verbose=2 "$APP" 2>&1 | grep -q "Authority=${IDENTITY}"; then
  echo "==> 已用「${IDENTITY}」签名，跳过"
else
  echo "==> 用「${IDENTITY}」重新签名 ${APP}"
  codesign -f -s "$IDENTITY" --deep --timestamp=none "$APP"
fi

codesign -dv --verbose=2 "$APP" 2>&1 | grep -E "Authority=|Identifier=" || true
echo "==> 完成（同一证书的辅助功能授权在重编译后仍有效）"
