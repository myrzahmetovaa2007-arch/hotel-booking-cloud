"""Cloud Function: триггер Object Storage (raw-uploads/reviews/*.json).

Поток: файл с отзывом -> Yandex Translate API (ru/en/kk) -> таблица review_translations (PostgreSQL)
и JSON с результатом в бакет processed-data.
"""
import json
import logging
import os
import ssl
import urllib.request

import boto3
import pg8000.native
from botocore.config import Config

log = logging.getLogger()
log.setLevel(logging.INFO)

TRANSLATE_URL = "https://translate.api.cloud.yandex.net/translate/v2/translate"
TARGET_LANGS = [x for x in os.getenv("TARGET_LANGS", "ru,en,kk").split(",") if x]
CA_FILE = os.path.join(os.path.dirname(__file__), "CA.pem")


def log_json(level: str, message: str, **extra) -> None:
    # JSON-строки в stdout попадают в Cloud Logging с уровнем из поля "level"
    print(json.dumps({"level": level, "service": "translate-review-function", "message": message, **extra},
                     ensure_ascii=False))


def s3_client():
    return boto3.client(
        "s3", endpoint_url=os.getenv("S3_ENDPOINT", "https://storage.yandexcloud.net"),
        region_name="ru-central1", aws_access_key_id=os.environ["S3_ACCESS_KEY"],
        aws_secret_access_key=os.environ["S3_SECRET_KEY"], config=Config(signature_version="s3v4"),
    )


def db_connect():
    if os.path.exists(CA_FILE):
        ctx = ssl.create_default_context(cafile=CA_FILE)
    else:  # без корневого сертификата — шифрование без проверки (только для учебных стендов)
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
    return pg8000.native.Connection(
        user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"], host=os.environ["DB_HOST"],
        port=int(os.getenv("DB_PORT", "5432")), database=os.environ["DB_NAME"], ssl_context=ctx,
    )


def translate(text: str, target: str, iam_token: str) -> dict:
    body = json.dumps({"folderId": os.environ["FOLDER_ID"], "texts": [text],
                       "targetLanguageCode": target}).encode()
    req = urllib.request.Request(
        TRANSLATE_URL, data=body, method="POST",
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {iam_token}"},
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        item = json.loads(resp.read())["translations"][0]
    return {"text": item["text"], "source": item.get("detectedLanguageCode")}


def process_object(bucket: str, key: str, iam_token: str) -> None:
    s3 = s3_client()
    review = json.loads(s3.get_object(Bucket=bucket, Key=key)["Body"].read())
    review_id, text = int(review["review_id"]), review["text"]

    results, source_lang = {}, None
    for lang in TARGET_LANGS:
        tr = translate(text, lang, iam_token)
        source_lang = source_lang or tr["source"]
        results[lang] = tr["text"]
    if source_lang:
        results.setdefault(source_lang, text)  # оригинал тоже кладём как «перевод» на свой язык

    conn = db_connect()
    try:
        for lang, tr_text in results.items():
            conn.run(
                "INSERT INTO review_translations (review_id, lang, text, source_lang) "
                "VALUES (:r, :l, :t, :s) "
                "ON CONFLICT (review_id, lang) DO UPDATE "
                "SET text = EXCLUDED.text, source_lang = EXCLUDED.source_lang",
                r=review_id, l=lang, t=tr_text, s=source_lang,
            )
        conn.run("UPDATE reviews SET original_language = :l WHERE id = :r", l=source_lang, r=review_id)
    finally:
        conn.close()

    s3.put_object(
        Bucket=os.environ["PROCESSED_BUCKET"], Key=f"translations/{review_id}.json",
        Body=json.dumps({"review_id": review_id, "source_lang": source_lang, "translations": results},
                        ensure_ascii=False).encode(),
        ContentType="application/json",
    )
    log_json("INFO", "review translated", review_id=review_id, langs=list(results))


def handler(event, context):
    iam_token = context.token["access_token"]  # токен сервисного аккаунта sa-functions
    failed = 0
    for msg in event.get("messages", []):
        details = msg.get("details", {})
        bucket, key = details.get("bucket_id"), details.get("object_id")
        try:
            process_object(bucket, key, iam_token)
        except Exception as exc:  # noqa: BLE001
            failed += 1
            log_json("ERROR", "failed to process object", bucket=bucket, key=key, error=str(exc))
    return {"statusCode": 200 if not failed else 500, "failed": failed}
