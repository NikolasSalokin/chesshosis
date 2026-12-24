#!/usr/bin/env python3
"""Авто-карта ChaosChess и локальный поиск (SQLite FTS5).

Запуск:
    python3 tools/project_map.py build
    python3 tools/project_map.py search "падение фигур" -n 6

Индекс и карта лежат в build/project-map/ (папка build/ в .gitignore).
Никаких внешних зависимостей: только стандартная библиотека Python.
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "build" / "project-map"
DB_PATH = OUT_DIR / "index.sqlite"
MAP_PATH = OUT_DIR / "PROJECT_MAP.md"

EXCLUDE_DIRS = {
    ".git",
    ".godot",
    ".venv",
    "venv",
    "__pycache__",
    "build",
    "dist",
    "node_modules",
}
SUFFIXES = {".gd", ".js", ".md", ".json", ".gdshader", ".cfg", ".ts"}
MAX_FILE_BYTES = 512 * 1024
MAX_CHUNK_LINES = 60
MAX_CHUNK_CHARS = 5000
MAP_SYMBOL_LIMIT = 18

GD_DECL = re.compile(
    r"^(?:class_name|class|extends|signal|const|enum|func|static\s+func)\b"
)
GD_FUNC = re.compile(r"^(?:static\s+)?func\s+([A-Za-z_]\w*)")
GD_NAMED = re.compile(r"^(class_name|class|enum|signal|const)\s+([A-Za-z_]\w*)")
JS_DECL = re.compile(
    r"^(?:async\s+)?(?:function|class|const|let|var)\s+[A-Za-z_$][\w$]*"
)
JS_FUNC = re.compile(r"^(?:async\s+)?function\s+([A-Za-z_$][\w$]*)\s*\(")
JS_CLASS = re.compile(r"^class\s+([A-Za-z_$][\w$]*)")
MD_HEADING = re.compile(r"^(#{1,6})\s+(.+?)\s*$")


def iter_files():
    """Файлы проекта, которые попадают в индекс."""
    files = []
    for path in sorted(ROOT.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT)
        if any(part in EXCLUDE_DIRS or part.startswith(".") for part in rel.parts[:-1]):
            continue
        if any(part in EXCLUDE_DIRS for part in rel.parts):
            continue
        if path.suffix.lower() not in SUFFIXES:
            continue
        if path.name in {"package-lock.json", "pnpm-lock.yaml"} or path.name.endswith(".min.js"):
            continue
        try:
            if path.stat().st_size > MAX_FILE_BYTES:
                continue
        except OSError:
            continue
        files.append((path, rel))
    return files


def read_lines(path: Path) -> list[str]:
    try:
        return path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []


def is_boundary(line: str, suffix: str) -> bool:
    if suffix == ".gd":
        return bool(GD_DECL.match(line))
    if suffix in {".js", ".ts"}:
        return bool(JS_DECL.match(line))
    if suffix == ".md":
        return bool(MD_HEADING.match(line))
    return False


def describe_line(line: str, suffix: str) -> tuple[str, str]:
    s = line.strip()
    if suffix == ".gd":
        m = GD_FUNC.match(s)
        if m:
            return "func", m.group(1)
        m = GD_NAMED.match(s)
        if m:
            return m.group(1), m.group(2)
        if s.startswith("static func"):
            return "func", ""
    if suffix in {".js", ".ts"}:
        m = JS_FUNC.match(s)
        if m:
            return "func", m.group(1)
        m = JS_CLASS.match(s)
        if m:
            return "class", m.group(1)
        m = re.match(r"^(?:async\s+)?function\s+([A-Za-z_$][\w$]*)", s)
        if m:
            return "func", m.group(1)
    if suffix == ".md":
        m = MD_HEADING.match(s)
        if m:
            return "heading", m.group(2)
    return "block", s[:80]


def chunk_file(lines: list[str], suffix: str) -> list[tuple[int, int, str, str, str]]:
    """Возвращает (start_line_1based, end_line_1based, kind, symbol, text)."""
    if not lines:
        return []
    segments: list[tuple[int, int]] = []
    start = 0
    for i in range(1, len(lines)):
        if is_boundary(lines[i], suffix):
            segments.append((start, i - 1))
            start = i
    segments.append((start, len(lines) - 1))

    chunks: list[tuple[int, int, str, str, str]] = []
    for seg_start, seg_end in segments:
        cur = seg_start
        while cur <= seg_end:
            end = min(seg_end, cur + MAX_CHUNK_LINES - 1)
            # Если кусок получился слишком большим по символам — режем сильнее.
            text = "\n".join(lines[cur : end + 1])
            while len(text) > MAX_CHUNK_CHARS and end > cur:
                end -= 1
                text = "\n".join(lines[cur : end + 1])
            first = lines[cur] if lines[cur].strip() else next(
                (ln for ln in lines[cur : end + 1] if ln.strip()), ""
            )
            kind, symbol = describe_line(first, suffix)
            if kind == "block":
                kind, symbol = describe_line(lines[cur], suffix)
            text = "\n".join(lines[cur : end + 1])
            if text.strip():
                chunks.append((cur + 1, end + 1, kind, symbol, text))
            cur = end + 1
    return chunks


def git_out(args: list[str], limit: int | None = None) -> str:
    try:
        res = subprocess.run(
            ["git", "-C", str(ROOT), *args],
            text=True,
            capture_output=True,
            timeout=10,
        )
    except Exception:
        return ""
    out = (res.stdout or "").strip()
    if limit is not None:
        out = "\n".join(out.splitlines()[:limit])
    return out


def file_map_symbols(chunks: list[tuple[int, int, str, str, str]]) -> list[tuple[str, str, int]]:
    """Символы файла для PROJECT_MAP.md: функции, классы, заголовки и т.д."""
    wanted = {"func", "class", "class_name", "enum", "heading"}
    out = []
    for start, _end, kind, symbol, _text in chunks:
        if kind in wanted and symbol:
            out.append((kind, symbol, start))
    return out


def build_index() -> tuple[int, int, str]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if DB_PATH.exists():
        DB_PATH.unlink()
    conn = sqlite3.connect(str(DB_PATH))
    conn.execute(
        "CREATE VIRTUAL TABLE chunks USING fts5("
        "path, kind, symbol, start_line UNINDEXED, end_line UNINDEXED, "
        "text, tokenize='unicode61 remove_diacritics 2')"
    )

    files = iter_files()
    total_chunks = 0
    file_sections: list[str] = []

    for path, rel in files:
        lines = read_lines(path)
        chunks = chunk_file(lines, path.suffix.lower())
        if not chunks:
            continue
        rel_s = rel.as_posix()
        conn.executemany(
            "INSERT INTO chunks(path, kind, symbol, start_line, end_line, text) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            [
                (rel_s, kind, symbol, start, end, text)
                for start, end, kind, symbol, text in chunks
            ],
        )
        total_chunks += len(chunks)

        symbols = file_map_symbols(chunks)
        file_sections.append(f"### {rel_s} ({len(lines)} строк)")
        if symbols:
            shown = symbols[:MAP_SYMBOL_LIMIT]
            parts = []
            for kind, symbol, line_no in shown:
                label = f"{kind} {symbol}" if kind != "heading" else symbol
                parts.append(f"`{label}` :{line_no}")
            text = ", ".join(parts)
            rest = len(symbols) - len(shown)
            if rest > 0:
                text += f" … ещё {rest}"
            file_sections.append(f"- {text}")
        else:
            first = next((ln.strip() for ln in lines if ln.strip()), "")
            if first:
                file_sections.append(f"- {first[:160]}")
        file_sections.append("")

    conn.commit()
    conn.close()

    now = dt.datetime.now().strftime("%Y-%m-%d %H:%M")
    log = git_out(["log", "--oneline", "-10"], limit=10) or "(нет данных git)"
    status = git_out(["status", "--short"], limit=30) or "(чисто)"

    map_text = f"""# Авто-карта проекта ChaosChess

Сгенерировано: {now}
Файлов в индексе: {len(files)}, фрагментов: {total_chunks}

Этот файл создаётся автоматически, его не нужно править руками.
`STATUS.md` тоже не обновляй вручную: актуальную структуру, последние коммиты
и незакоммиченные файлы даёт эта карта.

## Как пользоваться

```sh
python3 tools/project_map.py build
python3 tools/project_map.py search "переход сцена фигуры" -n 6
```

- `search` ищет по коду, комментариям, README/STATUS и тестам через SQLite FTS5.
- Если индекс отсутствует или устарел, `search` сам пересоберёт его.
- `build` обновляет `build/project-map/PROJECT_MAP.md` и индекс.
- Если поиск не нашёл нужное — используй `rg` по конкретному файлу.

## Запуск и проверки

- Все тесты по очереди: смотри `game/tests/test_*.gd` (обычно по одному):
  `godot --headless --path game -s res://tests/test_<имя>.gd`
- Импорт ассетов: `godot --headless --path game --import`
- Запуск игры: `godot --path game`
- Relay-тест: `node server/test_relay.js`

## Последние коммиты

```text
{log}
```

## Незакоммиченные файлы

```text
{status}
```

## Файлы и символы

{chr(10).join(file_sections)}
"""
    MAP_PATH.write_text(map_text, encoding="utf-8")
    return len(files), total_chunks, now


def index_is_stale() -> bool:
    if not DB_PATH.exists() or not MAP_PATH.exists():
        return True
    try:
        db_mtime = DB_PATH.stat().st_mtime
    except OSError:
        return True
    for path, _rel in iter_files():
        try:
            if path.stat().st_mtime > db_mtime:
                return True
        except OSError:
            continue
    return False


def query_terms(query: str) -> list[str]:
    # Буквы/цифры (включая кириллицу), без спецсимволов FTS5.
    return [t.lower() for t in re.findall(r"[^\W_]+", query, flags=re.UNICODE) if t]


def search_index(query: str, limit: int) -> list[tuple]:
    terms = query_terms(query)
    if not terms:
        return []
    if index_is_stale():
        build_index()
    conn = sqlite3.connect(f"file:{DB_PATH}?mode=ro", uri=True)
    try:
        rows: list[tuple] = []
        quoted_terms = [f'"{t.replace(chr(34), "")}"*' for t in terms]
        for op in ("AND", "OR"):
            match = f" {op} ".join(quoted_terms)
            try:
                rows = conn.execute(
                    "SELECT path, kind, symbol, start_line, end_line, "
                    "snippet(chunks, 5, '[[', ']]', ' … ', 32), "
                    "bm25(chunks, 4.0, 2.0, 6.0, 0.0, 0.0, 1.0) AS score "
                    "FROM chunks WHERE chunks MATCH ? "
                    "ORDER BY score LIMIT ?",
                    (match, limit),
                ).fetchall()
            except sqlite3.OperationalError:
                rows = []
            if rows:
                break
        return rows
    finally:
        conn.close()


def cmd_build(_args) -> int:
    n_files, n_chunks, now = build_index()
    print("Авто-карта проекта собрана:")
    print(f"  время: {now}")
    print(f"  файлов: {n_files}, фрагментов: {n_chunks}")
    print(f"  карта: {MAP_PATH.relative_to(ROOT)}")
    print(f"  индекс: {DB_PATH.relative_to(ROOT)}")
    return 0


def cmd_search(args) -> int:
    query = " ".join(args.query).strip()
    limit = max(1, min(int(args.limit), 50))
    rows = search_index(query, limit)
    if not rows:
        print(f"Ничего не найдено по запросу: {query}")
        print("Попробуй другие слова (синонимы, имена функций) или rg.")
        return 1
    print(f"Найдено по запросу «{query}» (показано до {limit}):")
    for idx, (path, kind, symbol, start, end, snippet, score) in enumerate(rows, 1):
        label = f"{kind} {symbol}".strip()
        snippet_one = re.sub(r"\s+", " ", snippet or "").strip()
        if len(snippet_one) > 420:
            snippet_one = snippet_one[:417] + "…"
        print(f"\n{idx}. {path}:{start}-{end}  [{label}]  score={score:.3f}")
        if snippet_one:
            print(f"   {snippet_one}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Авто-карта проекта ChaosChess и локальный FTS5-поиск"
    )
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("build", help="пересобрать карту и индекс в build/project-map/")
    p_search = sub.add_parser("search", help="найти код/документацию по запросу")
    p_search.add_argument("query", nargs="+", help="слова запроса")
    p_search.add_argument("-n", "--limit", type=int, default=6, help="сколько результатов (по умолчанию 6)")
    args = parser.parse_args()
    if args.cmd == "build":
        return cmd_build(args)
    if args.cmd == "search":
        return cmd_search(args)
    parser.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
