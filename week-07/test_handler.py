import json
import unittest
from decimal import Decimal
from unittest.mock import Mock, patch

import handler


class HandlerTests(unittest.TestCase):
    def test_existing_listing_and_key(self):
        table = Mock()
        table.get_item.return_value = {"Item": {"L_ListingID": "R100234", "L_City": "Sacramento"}}
        with patch.object(handler, "get_table", return_value=table):
            result = handler.lambda_handler({"pathParameters": {"id": "R100234"}}, None)
        self.assertEqual(result["statusCode"], 200)
        self.assertEqual(json.loads(result["body"])["L_City"], "Sacramento")
        table.get_item.assert_called_once_with(Key={"L_ListingID": "R100234"})

    def test_missing_record(self):
        table = Mock()
        table.get_item.return_value = {}
        with patch.object(handler, "get_table", return_value=table):
            result = handler.lambda_handler({"pathParameters": {"id": "missing"}}, None)
        self.assertEqual(result["statusCode"], 404)

    def test_invalid_path_does_not_query(self):
        with patch.object(handler, "get_table") as factory:
            for event in ({}, {"pathParameters": None}, {"pathParameters": {}},
                          {"pathParameters": {"id": " "}}):
                self.assertEqual(handler.lambda_handler(event, None)["statusCode"], 400)
            factory.assert_not_called()

    def test_dynamodb_decimal_serialization(self):
        table = Mock()
        table.get_item.return_value = {"Item": {"price": Decimal("450000"), "baths": Decimal("2.5")}}
        with patch.object(handler, "get_table", return_value=table):
            result = handler.lambda_handler({"pathParameters": {"id": "R100234"}}, None)
        self.assertEqual(json.loads(result["body"]), {"price": 450000, "baths": 2.5})

    def test_backend_error_not_exposed(self):
        table = Mock()
        table.get_item.side_effect = RuntimeError("internal backend details")
        with patch.object(handler, "get_table", return_value=table), self.assertLogs(handler.logger, level="ERROR"):
            result = handler.lambda_handler({"pathParameters": {"id": "R100234"}}, None)
        self.assertEqual(result["statusCode"], 500)
        self.assertNotIn("backend details", result["body"])


if __name__ == "__main__":
    unittest.main()
