# Tree-sitter

The comment check, `tools/lint/findComments.mjs`, finds comments with these tree-sitter files, copied unchanged from npm so the check needs only node: no npm install and no compiler.

| File | npm package | Version |
| --- | --- | --- |
| `web-tree-sitter.js`, `web-tree-sitter.wasm` | [web-tree-sitter](https://www.npmjs.com/package/web-tree-sitter) | 0.27.2 |
| `tree-sitter-lua.wasm` | [@tree-sitter-grammars/tree-sitter-lua](https://www.npmjs.com/package/@tree-sitter-grammars/tree-sitter-lua) | 0.4.1 |
| `tree-sitter-bash.wasm` | [tree-sitter-bash](https://www.npmjs.com/package/tree-sitter-bash) | 0.25.1 |
| `tree-sitter-python.wasm` | [tree-sitter-python](https://www.npmjs.com/package/tree-sitter-python) | 0.25.0 |

Each is MIT licensed; its license is the `LICENSE-` file with its name. To update one, copy the same files from the package's new version and run `luajit tools/lint/CommentLintTests.lua`.
