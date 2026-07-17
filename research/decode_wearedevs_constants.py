from __future__ import annotations

import ast
import re
import sys
from pathlib import Path


STRING_RE = re.compile(r'"(?:\\\d{1,3}|\\.|[^"\\])*"')


def lua_unescape(value: str) -> str:
    assert value.startswith('"') and value.endswith('"')
    body = value[1:-1]
    out: list[str] = []
    index = 0
    while index < len(body):
        if body[index] != "\\":
            out.append(body[index])
            index += 1
            continue

        index += 1
        if index >= len(body):
            out.append("\\")
            break

        if body[index].isdigit():
            match = re.match(r"\d{1,3}", body[index:])
            assert match
            out.append(chr(int(match.group(0), 10)))
            index += len(match.group(0))
            continue

        escapes = {
            "a": "\a",
            "b": "\b",
            "f": "\f",
            "n": "\n",
            "r": "\r",
            "t": "\t",
            "v": "\v",
            "\\": "\\",
            '"': '"',
            "'": "'",
        }
        out.append(escapes.get(body[index], body[index]))
        index += 1
    return "".join(out)


def eval_integer(expression: str) -> int:
    tree = ast.parse(expression, mode="eval")

    def visit(node: ast.AST) -> int:
        if isinstance(node, ast.Expression):
            return visit(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            value = int(node.value)
            if value != node.value:
                raise ValueError(f"non-integral number: {node.value}")
            return value
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.UAdd, ast.USub)):
            value = visit(node.operand)
            return value if isinstance(node.op, ast.UAdd) else -value
        if isinstance(node, ast.BinOp) and isinstance(node.op, (ast.Add, ast.Sub)):
            left = visit(node.left)
            right = visit(node.right)
            return left + right if isinstance(node.op, ast.Add) else left - right
        raise ValueError(f"unsupported arithmetic: {ast.dump(node)}")

    return visit(tree)


def extract_constant_literals(source: str) -> list[str]:
    match = re.search(r"local\s+[A-Za-z_]\w*\s*=\s*\{", source)
    if not match:
        raise ValueError("constant array not found")
    start = match.end()
    depth = 1
    index = start
    in_string = False
    escaped = False
    while index < len(source) and depth:
        character = source[index]
        if in_string:
            if escaped:
                escaped = False
            elif character == "\\":
                escaped = True
            elif character == '"':
                in_string = False
        elif character == '"':
            in_string = True
        elif character == "{":
            depth += 1
        elif character == "}":
            depth -= 1
        index += 1

    if depth:
        raise ValueError("unterminated constant array")
    segment = source[start : index - 1]
    return [lua_unescape(item.group(0)) for item in STRING_RE.finditer(segment)]


def extract_alphabet(source: str) -> dict[str, int]:
    def parse_candidate(body: str) -> dict[str, int]:
        entries = re.split(r"[,;]", body)
        alphabet: dict[str, int] = {}
        for raw_entry in entries:
            entry = raw_entry.strip()
            if not entry or "=" not in entry:
                continue

            key_text, expression = entry.split("=", 1)
            key_text = key_text.strip()
            expression = expression.strip()
            if re.fullmatch(r"[A-Za-z_]\w*", key_text):
                key = key_text
            else:
                key_match = STRING_RE.search(key_text)
                if not key_match:
                    continue
                key = lua_unescape(key_match.group(0))
            try:
                alphabet[key] = eval_integer(expression)
            except (SyntaxError, ValueError):
                continue
        return alphabet

    for table_match in re.finditer(
        r"local\s+[A-Za-z_]\w*\s*=\s*\{",
        source,
    ):
        start = table_match.end()
        depth = 1
        index = start
        in_string = False
        escaped = False
        while index < len(source) and depth:
            character = source[index]
            if in_string:
                if escaped:
                    escaped = False
                elif character == "\\":
                    escaped = True
                elif character == '"':
                    in_string = False
            elif character == '"':
                in_string = True
            elif character == "{":
                depth += 1
            elif character == "}":
                depth -= 1
            index += 1
        if depth:
            continue

        alphabet = parse_candidate(source[start : index - 1])
        if len(alphabet) == 64 and set(alphabet.values()) == set(range(64)):
            return alphabet

    raise ValueError("64-entry custom Base64 alphabet table not found")


def decode_custom_base64(value: str, alphabet: dict[str, int]) -> bytes:
    output = bytearray()
    accumulator = 0
    count = 0

    for index, character in enumerate(value):
        mapped = alphabet.get(character)
        if mapped is not None:
            accumulator += mapped * (64 ** (3 - count))
            count += 1
            if count == 4:
                output.extend(
                    (
                        accumulator // 65536,
                        (accumulator % 65536) // 256,
                        accumulator % 256,
                    )
                )
                accumulator = 0
                count = 0
            continue

        if character == "=":
            output.append(accumulator // 65536)
            next_character = value[index + 1] if index + 1 < len(value) else None
            if next_character != "=":
                output.append((accumulator % 65536) // 256)
            break

    return bytes(output)


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: decode_wearedevs_constants.py <input.lua> <output.txt>")
        return 2

    input_path = Path(sys.argv[1])
    output_path = Path(sys.argv[2])
    source = input_path.read_text(encoding="utf-8", errors="replace")
    literals = extract_constant_literals(source)
    alphabet = extract_alphabet(source)

    decoded: list[str] = []
    for literal in literals:
        value = decode_custom_base64(literal, alphabet)
        decoded.append(value.decode("utf-8", errors="backslashreplace"))

    output_path.write_text(
        "\n".join(f"{index + 1:04d}: {value}" for index, value in enumerate(decoded)),
        encoding="utf-8",
    )
    print(f"decoded={len(decoded)} alphabet={len(alphabet)} output={output_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
