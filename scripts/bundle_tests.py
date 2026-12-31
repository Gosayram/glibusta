#!/usr/bin/env python3
"""Join the offline test files into a few, one for each core of a CI runner.

Flutter compiles every test file on its own, which took four times longer than
running the tests. Files with `@Tags` (live, native) are left out.
"""

import shutil
from pathlib import Path

BUNDLES = 4
TESTS = Path(__file__).resolve().parent.parent / "test"
# Hidden, so the analyzer and the formatter do not look into it.
OUT = TESTS / ".bundle"


def bundle(files: list[str]) -> str:
    imports = "".join(f"import '../{file}' as t{i};\n" for i, file in enumerate(files))
    groups = "".join(f"  group('{file}', t{i}.main);\n" for i, file in enumerate(files))
    return (
        f"import 'package:flutter_test/flutter_test.dart';\n{imports}\nvoid main() {{\n{groups}}}\n"
    )


def main() -> None:
    files = [
        path
        for path in TESTS.rglob("*_test.dart")
        if "\n@Tags(" not in "\n" + path.read_text(encoding="utf-8")
    ]
    # The size stands for the time of a file, so the bundles end together.
    files.sort(key=lambda path: (-path.stat().st_size, path))
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir()
    for i in range(BUNDLES):
        part = sorted(path.relative_to(TESTS).as_posix() for path in files[i::BUNDLES])
        # Not `_test.dart`, or a plain `flutter test` would run every test twice.
        (OUT / f"bundle_{i}.dart").write_text(bundle(part), encoding="utf-8")
    print(f"{len(files)} test files in {BUNDLES} bundles")


if __name__ == "__main__":
    main()
