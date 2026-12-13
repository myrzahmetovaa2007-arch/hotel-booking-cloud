#!/usr/bin/env bash
# Собирает functions/translate_review/build/function.zip (код + зависимости + корневой сертификат Yandex).
set -euo pipefail
cd "$(dirname "$0")/../functions/translate_review"
rm -rf build && mkdir -p build/pkg
pip install --quiet --target build/pkg -r requirements.txt
cp index.py build/pkg/
curl -fsSL https://storage.yandexcloud.net/cloud-certs/CA.pem -o build/pkg/CA.pem || echo "WARN: CA.pem не скачан, будет шифрование без проверки"
(cd build/pkg && python3 -c "
import shutil; shutil.make_archive('../function', 'zip', '.')")
echo "OK: $(pwd)/build/function.zip"
