"""PropertyLite for the capstone: same routes as the original app, but data comes from DynamoDB."""
import logging
import os
from decimal import Decimal

from flask import Flask, jsonify, request

app = Flask(__name__)
logger = logging.getLogger(__name__)
VERSION = "1.1"
_table = None


def get_table():
    global _table
    if _table is None:
        import boto3
        _table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
    return _table


def clean(value):
    """Convert DynamoDB Decimals to plain JSON numbers."""
    if isinstance(value, Decimal):
        return int(value) if value == value.to_integral_value() else float(value)
    if isinstance(value, dict):
        return {k: clean(v) for k, v in value.items()}
    if isinstance(value, list):
        return [clean(v) for v in value]
    return value


def load_properties():
    table = get_table()
    items, kwargs = [], {}
    while True:
        resp = table.scan(**kwargs)
        items.extend(resp.get("Items", []))
        if "LastEvaluatedKey" not in resp:
            return items
        kwargs["ExclusiveStartKey"] = resp["LastEvaluatedKey"]


@app.route("/health")
def health():
    # Reports whether the secret was injected at runtime, never its value.
    return jsonify(status="ok", version=VERSION, config_loaded=bool(os.environ.get("APP_CONFIG_SECRET")))


@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    try:
        rows = load_properties()
    except Exception:
        logger.exception("Property scan failed")
        return jsonify(error="internal server error"), 500
    if city:
        rows = [r for r in rows if str(r.get("L_City", "")).lower() == city.lower()]
    return jsonify(clean(rows[:50]))


@app.route("/properties/<listing_id>")
def get_property(listing_id):
    try:
        item = get_table().get_item(Key={"L_ListingID": listing_id}).get("Item")
    except Exception:
        logger.exception("Property lookup failed")
        return jsonify(error="internal server error"), 500
    if not item:
        return jsonify(error="not found"), 404
    return jsonify(clean(item))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
