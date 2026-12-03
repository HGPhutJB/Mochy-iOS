#!/bin/sh
# Kiểm tra các mục tác giả yêu cầu giữ nguyên (credit, BuildGuard, dấu nguồn dựng). Thiếu mục nào thì thoát mã 1.
cd "$(dirname "$0")/.." || exit 2
fail=0
need() { # tệp, mẫu, mô tả
  if ! grep -q -- "$2" "$1" 2>/dev/null; then echo "THIẾU: $3 ($1)"; fail=1; fi
}
need Sources/AppDelegate.swift 'BuildGuard.isGenuine' 'cổng BuildGuard ở AppDelegate'
need Sources/RootViewController.swift 'BuildGuard.enforce' 'điểm kiểm tra thứ hai của BuildGuard'
need Sources/BuildGuard.swift 'UnofficialViewController' 'màn hình thông báo không chính thức'
need Sources/BuildGuard.swift 'originOK' 'kiểm tra nguồn dựng'
need Sources/BuildGuard.swift 'sealOK' 'kiểm tra con dấu'
need Sources/Updater.swift 'BuildGuard.isGenuine' 'kiểm tra BuildGuard ở Updater'
need Sources/CreditsViewController.swift 'pucpucpuc' 'credit tác giả'
need build.sh 'MochyOrigin' 'dấu nguồn dựng MochyOrigin'
need build.sh 'MochySeal' 'dấu nguồn dựng MochySeal'
need NOTICE 'Mochy Music' 'tệp NOTICE'
[ -f tools/RESTORE.md ] || { echo "THIẾU: tools/RESTORE.md"; fail=1; }
[ -f AGENTS.md ] || { echo "THIẾU: AGENTS.md"; fail=1; }
[ $fail -eq 0 ] && echo "Kiểm tra toàn vẹn: đạt" || echo "Kiểm tra toàn vẹn: KHÔNG ĐẠT"
exit $fail
