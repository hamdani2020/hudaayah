"""Test-wide guard: no test may reach Quran Foundation over the network.

Tests that need QF data patch the adapter or `requests` themselves; anything else
fails fast with a connection error (which the adapter maps to `upstream_unavailable`).
"""
from unittest.mock import patch

import pytest
import requests


@pytest.fixture(autouse=True)
def _no_qf_network():
    err = requests.ConnectionError("network disabled in tests")
    with patch("apps.quran_content.client.requests.get", side_effect=err), \
         patch("apps.quran_content.client.requests.post", side_effect=err):
        yield
