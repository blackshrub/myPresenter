"""Check both sides of the myPlan boundary without logging documents or credentials."""
import json
import subprocess
import sys
from pathlib import Path

import yaml
from aiohttp import web
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[3]
SPEC = yaml.safe_load((ROOT/"contracts/myplan/openapi.yaml").read_text())
PREFIX = SPEC["servers"][0]["url"]


def check(schema, data):
    validator = Draft202012Validator({"components": SPEC["components"], **schema})
    error = next(validator.iter_errors(data), None)
    if error:
        raise AssertionError(f"Schema mismatch at {error.json_path} ({error.validator})")


@web.middleware
async def check_http(request, handler):
    """Exercise actual app requests and successful gateway replies in browser scenarios."""
    response = await handler(request)
    route = request.match_info.route.resource
    if (route and route.canonical.startswith(PREFIX) and request.method != "HEAD"
            and 200 <= response.status < 300):
        operation = SPEC["paths"][route.canonical.removeprefix(PREFIX)][request.method.lower()]
        try:
            if request.content_type == "application/json":
                # aiohttp caches the consumed body. Large edits use a sized clone
                # instead and are checked by the direct round-trip test.
                raw = await request.read()
                if raw:
                    check(operation["requestBody"]["content"]["application/json"]["schema"], json.loads(raw))
            result = operation["responses"][str(response.status)]
            if response.content_type == "application/json" and isinstance(response, web.Response):
                check(result["content"]["application/json"]["schema"], json.loads(response.body))
        except (AssertionError, KeyError) as error:
            print(f"Contract failure: {operation['operationId']} {error}", flush=True)
            raise
    return response


def booth_fields():
    """Inspect the descriptors used to generate myPresenter's Rust and Dart bindings."""
    output = subprocess.check_output([
        "cargo", "run", "--quiet", "--locked", "--manifest-path", "tools/api-codegen/Cargo.toml",
        "--", "--fields"], cwd=ROOT, text=True)
    fields = {}
    for line in output.splitlines():
        message, name, label, kind = line.split()
        fields.setdefault(message, {})[name] = (label, kind)
    return fields


def check_booth(fields):
    schemas = SPEC["components"]["schemas"]
    mappings = SPEC["x-booth"]
    scalar = {"TYPE_STRING": "string", "TYPE_BOOL": "boolean", "TYPE_FLOAT": "number",
              "TYPE_DOUBLE": "number", "TYPE_UINT32": "integer", "TYPE_INT32": "integer",
              "TYPE_INT64": "string", "TYPE_UINT64": "string", "DisplayPreset": "object"}

    def wire_type(node):
        if "anyOf" in node:
            return next(wire_type(t) for t in node["anyOf"] if t.get("type") != "null")
        if "$ref" in node:
            ref = node["$ref"].split("/")[-1]
            return ref if "properties" in schemas[ref] else wire_type(schemas[ref])
        if "enum" in node and all(isinstance(v, str) for v in node["enum"]):
            return "string"
        if node.get("type") == "array":
            return wire_type(node["items"]) + "[]"
        return node["type"]

    for message, projection in mappings.items():
        props = schemas[projection["schema"]]["properties"]
        names = projection.get("rename", {})
        remote = fields[message]
        booth, local = set(projection.get("booth", [])), set(projection.get("local", []))
        assert booth <= remote.keys() and local <= props.keys() and names.keys() <= remote.keys(), message
        expected = {names.get(key, key) for key in remote.keys() - booth}
        difference = expected ^ (props.keys() - local)
        assert not difference, f"{message} ↔ {projection['schema']}: {sorted(difference)}"
        for key in remote.keys() - booth:
            label, kind = remote[key]
            node = props[names.get(key, key)]
            if kind in mappings:
                wanted = mappings[kind]["schema"]
            elif kind in scalar:
                wanted = scalar[kind]
            else:
                assert kind in fields and all(t == "ENUM" for t, _ in fields[kind].values()), kind
                wanted = "string"
                if "enum" in node:
                    assert set(node["enum"]) == {name for name, (_, n) in fields[kind].items() if n != "0"}, kind
            if message == "PlanAttachment" and key == "bytes":
                # The gateway caps each upload at 512 MiB and returns a JSON number.
                assert kind == "TYPE_UINT64"
                wanted = "integer"
            if label == "LABEL_REPEATED":
                wanted += "[]"
            if label == "MAP":
                assert wire_type(node) == "object", f"{message}.{key}: a map is a JSON object"
                node = node["additionalProperties"]
            actual = wire_type(node)
            assert wanted == actual, f"{message}.{key}: expected {wanted}, got {actual}"
    # A new kind also needs a matching oneOf branch, not just a property.
    kinds = {row["required"][0] for row in schemas["Item"]["oneOf"]}
    assert kinds == {key for key, (tag, _) in fields["Item"].items() if tag == "ONEOF"}
    print("Verified", len(mappings), "myPresenter projections against compiled protobuf descriptors")


if __name__ == "__main__":
    sys.path.insert(0, str(ROOT / "gateway"))
    from plan_conflicts import CARD_KINDS

    descriptors = booth_fields()
    assert CARD_KINDS == {name for name, (label, _) in descriptors["Item"].items() if label == "ONEOF"}
    check_booth(descriptors)
    # Exercise the guard itself. These mutations must fail without changing the source.
    for message, name, altered in [
        ("Item", "futureField", ("LABEL_OPTIONAL", "TYPE_BOOL")),
        ("Segment", "items", ("LABEL_OPTIONAL", "Item")),
        ("Rundown", "revision", ("LABEL_OPTIONAL", "TYPE_UINT32")),
        ("Item", "media", ("LABEL_OPTIONAL", "MediaItem")),
    ]:
        try:
            check_booth(descriptors | {message: descriptors[message] | {name: altered}})
        except AssertionError:
            continue
        raise AssertionError(f"Missed drift in {message}.{name}")
    print("Rejected added fields, incorrect cardinality, changed wire types and broken oneofs")
