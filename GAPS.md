# GAPS: meme-transpiler-c

## Parser & Transpiler Status

Across all canonical benchmark programs required by `PLAN.md`:
1. `examples/hello.meme`
2. `examples/fizzbuzz.meme`
3. `examples/advanced/512_cli_argument_router.meme`
4. `examples/advanced/538_recursive_optional.meme`
5. `examples/advanced/539_json_record_collections.meme`
6. `examples/advanced/540_json_nested_records.meme`
7. `projects/meme-parser/examples/541_sha256.meme`

**Gaps Count: 0.**
Every construct used in these programs parses with zero opaque nodes using `--provider heuristic`, passes static verification by `checker.meme`, and transpiles to clean, valid C11 code matching the behavior of the reference compiler.

---

## Clean Refusal Contract

Per `PLAN.md`, the transpiler never emits silently-broken C code. Any construct outside the supported subset exits with code 1 and outputs:
```
transpile: construct '<kind>' is outside the transpiler subset (line L)
```

### Refused Constructs

1. **Parent-Relative Imports**:
   - `use ../outside_module`
   - Refusal message: `transpile: construct 'parent-relative use' is outside the transpiler subset (line L)`
   - Reason: Sibling imports (`use module_name` in same directory) are fully supported and recursively transpiled. Navigating into parent directories is outside the self-hosting rung 11 scope.

2. **Opaque Parser Nodes**:
   - Unrecognized or non-standard syntax resulting in opaque nodes (`opaque`) is caught during code generation and rejected cleanly with the construct name and line number.

3. **Static Verification Failures**:
   - Any program failing static type checks (e.g., assigning a `String` to an `Int`) is refused at the checker phase before codegen begins.
