"""QF cache keys are namespaced by QF_ENV so pre-live data is never served in production."""
from unittest import mock

from django.core.cache import cache
from django.test import SimpleTestCase, override_settings

from apps.quran_content.client import QuranFoundationClient


class EnvCacheKeyTests(SimpleTestCase):
    def setUp(self):
        cache.clear()

    @override_settings(QF_ENV="prelive")
    def test_content_cached_per_env(self):
        client = QuranFoundationClient()
        with mock.patch.object(client, "_content_get", return_value={"env": "prelive"}) as get:
            self.assertEqual(client.get_chapters(), {"env": "prelive"})
            client.get_chapters()
            self.assertEqual(get.call_count, 1)

        with override_settings(QF_ENV="production"):
            with mock.patch.object(client, "_content_get", return_value={"env": "production"}) as get:
                self.assertEqual(client.get_chapters(), {"env": "production"})
                self.assertEqual(get.call_count, 1)

    # CI has no QF credentials, so the test supplies its own (no network is used).
    @override_settings(QF_ENV="prelive", QF_CLIENT_ID="test-id", QF_CLIENT_SECRET="test-secret")
    def test_token_cached_per_env(self):
        client = QuranFoundationClient()
        with mock.patch("apps.quran_content.client.requests.post") as post:
            post.return_value.status_code = 200
            post.return_value.json.return_value = {"access_token": "pre", "expires_in": 3600}
            self.assertEqual(client._get_token(), "pre")
        with override_settings(QF_ENV="production"):
            client = QuranFoundationClient()
            with mock.patch("apps.quran_content.client.requests.post") as post:
                post.return_value.status_code = 200
                post.return_value.json.return_value = {"access_token": "prod", "expires_in": 3600}
                self.assertEqual(client._get_token(), "prod")
