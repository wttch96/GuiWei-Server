#!/usr/bin/env bash
# 启动前端（Linux / macOS / Git Bash）
set -euo pipefail

cd "$(dirname "$0")/frontend"

if ! command -v npm >/dev/null 2>&1; then
  echo "[错误] 未找到 npm，请先安装 Node.js 18+ 并加入 PATH。" >&2
  echo "       如果使用 fnm / nvm，请先执行 fnm use 或 nvm use。" >&2
  exit 1
fi

if [ ! -d "node_modules" ]; then
  echo "正在安装前端依赖 ..."
  npm install
fi

echo
echo "本机管理后台：http://127.0.0.1:5173"
echo "请确保后端已在 http://127.0.0.1:5555 运行。"
echo "按 Ctrl+C 停止服务。"
echo
exec npm run dev
