"""Локальная проверка логики без облака: python test_local.py"""
import json
from unittest import mock

import index


def test_translate_parses_response():
    fake = mock.MagicMock()
    fake.__enter__.return_value.read.return_value = json.dumps(
        {"translations": [{"text": "Отличный отель", "detectedLanguageCode": "en"}]}
    ).encode()
    env = mock.patch.dict("os.environ", {"FOLDER_ID": "f1"})
    with env, mock.patch("urllib.request.urlopen", return_value=fake):
        assert index.translate("Great hotel", "ru", "token") == {"text": "Отличный отель", "source": "en"}


if __name__ == "__main__":
    test_translate_parses_response()
    print("ok")
