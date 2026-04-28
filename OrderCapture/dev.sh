#!/bin/bash
# 开发快速更新脚本：编译 + 打包 + 重启

set -e

echo "⏳ 编译中..."
swift build -c release 2>&1 | tail -5

echo "🔄 打包中..."
# 关闭正在运行的应用
pkill -x OrderCapture 2>/dev/null || true
sleep 0.5

# 运行打包脚本
./package.sh

echo "🚀 启动应用..."
open dist/OrderCapture.app

echo "✅ 完成！应用位于: dist/OrderCapture.app"
