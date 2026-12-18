"""PropertyLite read path. Table access is injected in local tests."""
import json
import logging
import os
from decimal import Decimal

logger = logging.getLogger(__name__)
_table = None


def get_table():
    global _table
    if _table is None:
        import boto3
        _table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
    return _table


def encode_number(value):
    if isinstance(value, Decimal):
        return int(value) if value == value.to_integral_value() else float(value)
    raise TypeError("Unsupported JSON value")


def response(status, body):
    return {"statusCode": status,
            "headers": {"content-type": "application/json"},
            "body": json.dumps(body, default=encode_number)}


def lambda_handler(event, context):
    listing_id = (event.get("pathParameters") or {}).get("id")
    if not isinstance(listing_id, str) or not listing_id.strip():
        return response(400, {"error": "missing listing id"})
    try:
        item = get_table().get_item(Key={"L_ListingID": listing_id}).get("Item")
        if item is None:
            return response(404, {"error": "not found"})
        return response(200, item)
    except Exception:
        logger.exception("Property lookup failed")
        return response(500, {"error": "internal server error"})
