# Builds tree-sitter-swift's native binding from the parser its tag ships, in place of the package's own binding.gyp,
# whose steps regenerate the parser with the tree-sitter CLI
{
  "targets": [
    {
      "target_name": "tree_sitter_swift_binding",
      "dependencies": [
        "<!(node -p \"require('node-addon-api').targets\"):node_addon_api_except",
      ],
      "include_dirs": ["src"],
      "sources": ["bindings/node/binding.cc", "src/parser.c", "src/scanner.c"],
      "cflags_c": ["-std=c11"],
    }
  ]
}
