#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

TRANSPILER_BIN="${TRANSPILER_BIN:-$REPO_DIR/transpiler_c_bin}"

if [ ! -f "$TRANSPILER_BIN" ]; then
    echo "$TRANSPILER_BIN not found; building..."
    uv run --project /mnt/ssd/projects/meme meme build main.meme -o "$TRANSPILER_BIN"
fi

TMP_DIR=$(mktemp -d -t meme_oracle_XXXXXX)
trap 'rm -rf "$TMP_DIR"' EXIT

passed=0
failed=0

run_oracle_case() {
    local name="$1"
    local source_file="$2"
    shift 2
    local argv=("$@")

    echo -n "Running oracle test: $name ... "

    # 1. Reference compile & build
    uv run --project /mnt/ssd/projects/meme meme compile "$source_file" --provider heuristic --target c -o "$TMP_DIR/a.c"
    gcc -O2 "$TMP_DIR/a.c" -lm -o "$TMP_DIR/a"

    # 2. Transpiler compile & build
    "$TRANSPILER_BIN" transpile "$source_file" -o "$TMP_DIR/b.c"
    gcc -O2 "$TMP_DIR/b.c" -lm -o "$TMP_DIR/b"

    # 3. Execute reference in TMP_DIR
    set +e
    if [ ${#argv[@]} -gt 0 ]; then
        (cd "$TMP_DIR" && ./a "${argv[@]}") > "$TMP_DIR/a.out" 2> "$TMP_DIR/a.err"
        local a_code=$?
    else
        (cd "$TMP_DIR" && ./a) > "$TMP_DIR/a.out" 2> "$TMP_DIR/a.err"
        local a_code=$?
    fi

    # Clean up any leftover json files from test
    rm -f "$TMP_DIR/tmp_profile.json" "$TMP_DIR/tmp_order_540.json" tmp_profile.json tmp_order_540.json

    # 4. Execute transpiled binary in TMP_DIR
    if [ ${#argv[@]} -gt 0 ]; then
        (cd "$TMP_DIR" && ./b "${argv[@]}") > "$TMP_DIR/b.out" 2> "$TMP_DIR/b.err"
        local b_code=$?
    else
        (cd "$TMP_DIR" && ./b) > "$TMP_DIR/b.out" 2> "$TMP_DIR/b.err"
        local b_code=$?
    fi

    # Clean up any leftover json files from test
    rm -f "$TMP_DIR/tmp_profile.json" "$TMP_DIR/tmp_order_540.json" tmp_profile.json tmp_order_540.json
    set -e

    # 5. Compare stdout
    if ! diff -u "$TMP_DIR/a.out" "$TMP_DIR/b.out" > "$TMP_DIR/diff.log"; then
        echo "FAILED (stdout mismatch)"
        cat "$TMP_DIR/diff.log"
        failed=$((failed + 1))
        return 1
    fi

    # 6. Compare exit code
    if [ "$a_code" -ne "$b_code" ]; then
        echo "FAILED (exit code mismatch: reference=$a_code, transpiled=$b_code)"
        failed=$((failed + 1))
        return 1
    fi

    echo "PASS"
    passed=$((passed + 1))
}

run_negative_check_case() {
    local name="$1"
    local source_file="$2"

    echo -n "Running negative check test: $name ... "
    set +e
    "$TRANSPILER_BIN" check "$source_file" > "$TMP_DIR/neg_chk.out" 2> "$TMP_DIR/neg_chk.err"
    local chk_code=$?
    set -e

    if [ "$chk_code" -ne 1 ]; then
        echo "FAILED (expected exit 1, got $chk_code)"
        cat "$TMP_DIR/neg_chk.out" "$TMP_DIR/neg_chk.err"
        failed=$((failed + 1))
        return 1
    fi

    echo "PASS"
    passed=$((passed + 1))
}

echo "=== MEMELANG C-TRANSPILER ORACLE ACCEPTANCE SUITE ==="

# 1. Hello World
run_oracle_case "hello" "/mnt/ssd/projects/meme/examples/hello.meme"

# 2. FizzBuzz
run_oracle_case "fizzbuzz" "/mnt/ssd/projects/meme/examples/fizzbuzz.meme"

# 3. 512 CLI Argument Router (no args, 1 arg, 2 args)
run_oracle_case "512_cli_router_no_args" "/mnt/ssd/projects/meme/examples/advanced/512_cli_argument_router.meme"
run_oracle_case "512_cli_router_1_arg" "/mnt/ssd/projects/meme/examples/advanced/512_cli_argument_router.meme" "deploy"
run_oracle_case "512_cli_router_2_args" "/mnt/ssd/projects/meme/examples/advanced/512_cli_argument_router.meme" "deploy" "prod"

# 4. 538 Recursive Optional Record
run_oracle_case "538_recursive_optional" "/mnt/ssd/projects/meme/examples/advanced/538_recursive_optional.meme"

# 5. 539 JSON Record Collections
run_oracle_case "539_json_record_collections" "/mnt/ssd/projects/meme/examples/advanced/539_json_record_collections.meme"

# 6. 540 JSON Nested Records
run_oracle_case "540_json_nested_records" "/mnt/ssd/projects/meme/examples/advanced/540_json_nested_records.meme"

# 7. 541 SHA256
run_oracle_case "541_sha256" "/mnt/ssd/projects/meme/projects/meme-parser/examples/541_sha256.meme"

# 8. 527 JSON Records (format with decimals)
run_oracle_case "527_json_records" "/mnt/ssd/projects/meme/examples/advanced/527_json_records.meme"

# 9. Parent-relative use
run_oracle_case "parent_relative_probe" "$REPO_DIR/tests/fixtures/parent_relative/nested/probe.meme"

# 10. Batch C1 oracle & negative static-check cases
run_oracle_case "batch_c1_strings" "$REPO_DIR/tests/fixtures/batch_c1_strings.meme"
run_oracle_case "batch_c1_numbers" "$REPO_DIR/tests/fixtures/batch_c1_numbers.meme"
run_oracle_case "batch_c1_compositions" "$REPO_DIR/tests/fixtures/batch_c1_compositions.meme"
run_oracle_case "batch_c1_oob_neg" "$REPO_DIR/tests/fixtures/batch_c1_oob_neg.meme"
run_oracle_case "batch_c1_oob_hi" "$REPO_DIR/tests/fixtures/batch_c1_oob_hi.meme"
run_oracle_case "batch_c1_parse_int_err" "$REPO_DIR/tests/fixtures/batch_c1_parse_int_err.meme"
run_negative_check_case "batch_c1_opaque" "$REPO_DIR/tests/fixtures/batch_c1_opaque.meme"
run_negative_check_case "batch_c1_record_opaque" "$REPO_DIR/tests/fixtures/batch_c1_record_opaque.meme"
run_negative_check_case "batch_c1_list_contains" "$REPO_DIR/tests/fixtures/batch_c1_list_contains.meme"
run_negative_check_case "batch_c1_or_else_non_opt" "$REPO_DIR/tests/fixtures/batch_c1_or_else_non_opt.meme"

# 11. Security audit regressions (injection rejection, JSON bounds, symlink refusal)
run_negative_check_case "security_read_json_inj" "$REPO_DIR/tests/fixtures/security_read_json_inj.meme"
run_negative_check_case "security_empty_coll_inj" "$REPO_DIR/tests/fixtures/security_empty_coll_inj.meme"
run_oracle_case "security_json_bounds" "$REPO_DIR/tests/fixtures/security_json_bounds.meme"
rm -f "$TMP_DIR"/sec_*.json

# Runtime symlink refusal check on transpiled binary (write file, write json, dangling symlink)
cat > "$TMP_DIR/sec_sym.meme" <<'EOF'
record Item:
    name: String

define cmd: String as argument 1
if cmd == "write":
    write file "sec_link.txt" with "pwned"
else if cmd == "json":
    write Item(name="pwned") as json to file "sec_link.txt"
else if cmd == "dangling":
    write file "sec_dangling.txt" with "pwned"
EOF
"$TRANSPILER_BIN" transpile "$TMP_DIR/sec_sym.meme" -o "$TMP_DIR/sec_sym.c"
gcc -O2 "$TMP_DIR/sec_sym.c" -lm -o "$TMP_DIR/sec_sym"
echo -n "SAFE_TARGET" > "$TMP_DIR/sec_victim.txt"
ln -sf "$TMP_DIR/sec_victim.txt" "$TMP_DIR/sec_link.txt"
ln -sf "$TMP_DIR/sec_missing_target.txt" "$TMP_DIR/sec_dangling.txt"
for op in write json dangling; do
    echo -n "Running symlink security test ($op) ... "
    set +e
    (cd "$TMP_DIR" && ./sec_sym "$op") >/dev/null 2>&1
    rc=$?
    set -e
    if [ "$rc" -eq 0 ] || [ "$(cat "$TMP_DIR/sec_victim.txt")" != "SAFE_TARGET" ] || [ -e "$TMP_DIR/sec_missing_target.txt" ]; then
        echo "FAILED ($op rc=$rc)"
        failed=$((failed + 1))
    else
        echo "PASS"
        passed=$((passed + 1))
    fi
done

echo ""
echo "=== Summary ==="
echo "Total passed: $passed"
echo "Total failed: $failed"

if [ "$failed" -gt 0 ]; then
    exit 1
fi

echo "ALL ORACLE TESTS PASSED."
exit 0
