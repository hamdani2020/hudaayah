import pytest
from django.test import override_settings
from rest_framework.test import APIClient

from apps.common.views import parse_version

URL = "/api/v1/app-config/"


@pytest.mark.parametrize("raw,expected", [
    ("1.2.3", (1, 2, 3)), ("1.1.1+6", (1, 1, 1)), ("2", (2,)),
    ("", None), ("abc", None), (None, None), ("1.x", None),
])
def test_parse_version(raw, expected):
    assert parse_version(raw) == expected


@override_settings(MIN_SUPPORTED_APP_VERSION="")
def test_no_minimum_means_no_update_required():
    body = APIClient().get(URL, {"version": "0.0.1"}).json()
    assert body["min_supported_version"] is None and body["update_required"] is False


@override_settings(MIN_SUPPORTED_APP_VERSION="1.2.0", PLAY_STORE_URL="https://play.example/app")
def test_older_version_must_update_and_newer_does_not():
    c = APIClient()
    old = c.get(URL, {"version": "1.1.1+6"}).json()
    assert old == {"min_supported_version": "1.2.0", "update_required": True,
                   "update_url": "https://play.example/app"}
    assert c.get(URL, {"version": "1.2.0"}).json()["update_required"] is False
    assert c.get(URL, {"version": "1.10.0"}).json()["update_required"] is False


@override_settings(MIN_SUPPORTED_APP_VERSION="1.2.0")
def test_missing_or_garbage_version_never_blocks():
    c = APIClient()
    assert c.get(URL).json()["update_required"] is False
    assert c.get(URL, {"version": "banana"}).json()["update_required"] is False
    assert c.get(URL).json()["min_supported_version"] == "1.2.0"


def test_endpoint_is_public():
    assert APIClient().get(URL).status_code == 200
