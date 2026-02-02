import json
import os
import re
from datetime import datetime, timezone

import boto3

TABLE_NAME = os.environ["TABLE_NAME"]
ALLOWED_ORIGIN = os.environ.get("ALLOWED_ORIGIN", "")

dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)

MAX_PAGE_SIZE = 100
DEFAULT_PAGE_SIZE = 50

TAG_ID_PATTERN = re.compile(r"^[0-9A-Fa-f]{8,14}$")
SPOTIFY_URI_PATTERN = re.compile(r"^spotify:(album|playlist):[A-Za-z0-9]{22}$")
MAX_NAME_LENGTH = 300


def cors_headers():
    return {
        "Access-Control-Allow-Origin": ALLOWED_ORIGIN if ALLOWED_ORIGIN else "*",
        "Access-Control-Allow-Headers": "Content-Type,x-api-key",
        "Access-Control-Allow-Methods": "GET,PUT,DELETE,OPTIONS",
        "Content-Type": "application/json",
    }


def lambda_handler(event, context):
    method = event["httpMethod"]
    path_params = event.get("pathParameters") or {}
    tag_id = path_params.get("tagId")

    if method == "GET" and tag_id:
        return handle_get(tag_id)
    elif method == "GET" and not tag_id:
        return handle_list(event)
    elif method == "PUT" and tag_id:
        return handle_put(tag_id, event)
    elif method == "DELETE" and tag_id:
        return handle_delete(tag_id)
    else:
        return response(405, {"error": f"Method {method} not allowed"})


def format_tag(item):
    tag = {
        "tagId": item["tagId"],
        "albumUri": item["albumUri"],
        "albumName": item["albumName"],
        "artistName": item["artistName"],
    }
    if "createdAt" in item:
        tag["createdAt"] = item["createdAt"]
    if "updatedAt" in item:
        tag["updatedAt"] = item["updatedAt"]
    return tag


def handle_list(event):
    query_params = event.get("queryStringParameters") or {}

    limit = DEFAULT_PAGE_SIZE
    if "limit" in query_params:
        try:
            limit = min(int(query_params["limit"]), MAX_PAGE_SIZE)
        except ValueError:
            pass

    scan_kwargs = {"Limit": limit}

    if "startKey" in query_params:
        scan_kwargs["ExclusiveStartKey"] = {"tagId": query_params["startKey"]}

    result = table.scan(**scan_kwargs)
    items = result.get("Items", [])
    tags = [format_tag(item) for item in items]

    body = {"tags": tags}
    if "LastEvaluatedKey" in result:
        body["nextKey"] = result["LastEvaluatedKey"]["tagId"]

    return response(200, body)


def handle_get(tag_id):
    result = table.get_item(Key={"tagId": tag_id})
    item = result.get("Item")
    if not item:
        return response(404, {"error": "Tag not found"})
    return response(200, format_tag(item))


def handle_put(tag_id, event):
    if not TAG_ID_PATTERN.match(tag_id):
        return response(400, {"error": "Invalid tag ID format. Expected 8-14 hex characters."})

    try:
        body = json.loads(event.get("body") or "{}")
    except json.JSONDecodeError:
        return response(400, {"error": "Invalid JSON body"})

    for field in ("albumUri", "albumName", "artistName"):
        if field not in body or not isinstance(body[field], str) or not body[field].strip():
            return response(400, {"error": f"Missing or empty required field: {field}"})

    album_uri = body["albumUri"].strip()
    album_name = body["albumName"].strip()
    artist_name = body["artistName"].strip()

    if not SPOTIFY_URI_PATTERN.match(album_uri):
        return response(400, {"error": "Invalid Spotify URI format. Expected spotify:album:<id> or spotify:playlist:<id>."})

    if len(album_name) > MAX_NAME_LENGTH:
        return response(400, {"error": f"albumName exceeds {MAX_NAME_LENGTH} characters."})

    if len(artist_name) > MAX_NAME_LENGTH:
        return response(400, {"error": f"artistName exceeds {MAX_NAME_LENGTH} characters."})

    now = datetime.now(timezone.utc).isoformat()

    existing = table.get_item(Key={"tagId": tag_id}).get("Item")
    created_at = existing["createdAt"] if existing and "createdAt" in existing else now

    table.put_item(Item={
        "tagId": tag_id,
        "albumUri": album_uri,
        "albumName": album_name,
        "artistName": artist_name,
        "createdAt": created_at,
        "updatedAt": now,
    })

    return response(200, {"message": "Tag saved"})


def handle_delete(tag_id):
    table.delete_item(Key={"tagId": tag_id})
    return response(200, {"message": "Tag deleted"})


def response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": cors_headers(),
        "body": json.dumps(body),
    }
