import unittest
from decimal import Decimal
from unittest.mock import Mock, patch

import app as appmod


class AppTests(unittest.TestCase):
    def setUp(self):
        self.client = appmod.app.test_client()

    def test_health_reports_version_and_config_flag(self):
        with patch.dict("os.environ", {"APP_CONFIG_SECRET": "x"}):
            body = self.client.get("/health").get_json()
        self.assertEqual(body, {"status": "ok", "version": "1.1", "config_loaded": True})

    def test_get_property_found(self):
        table = Mock()
        table.get_item.return_value = {"Item": {"L_ListingID": "R100001", "L_SystemPrice": Decimal("450000")}}
        with patch.object(appmod, "get_table", return_value=table):
            resp = self.client.get("/properties/R100001")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.get_json()["L_SystemPrice"], 450000)
        table.get_item.assert_called_once_with(Key={"L_ListingID": "R100001"})

    def test_get_property_missing(self):
        table = Mock()
        table.get_item.return_value = {}
        with patch.object(appmod, "get_table", return_value=table):
            self.assertEqual(self.client.get("/properties/NOPE").status_code, 404)

    def test_list_filters_city_case_insensitively(self):
        rows = [{"L_ListingID": "1", "L_City": "Sacramento"}, {"L_ListingID": "2", "L_City": "San Jose"}]
        with patch.object(appmod, "load_properties", return_value=rows):
            body = self.client.get("/properties?city=sacramento").get_json()
        self.assertEqual([r["L_ListingID"] for r in body], ["1"])

    def test_backend_error_is_not_exposed(self):
        table = Mock()
        table.get_item.side_effect = RuntimeError("internal details")
        with patch.object(appmod, "get_table", return_value=table), self.assertLogs(appmod.logger, level="ERROR"):
            resp = self.client.get("/properties/R100001")
        self.assertEqual(resp.status_code, 500)
        self.assertNotIn("internal details", resp.get_data(as_text=True))


if __name__ == "__main__":
    unittest.main()
