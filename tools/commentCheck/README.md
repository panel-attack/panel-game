# Comment check

A git pre-commit hook that lists each comment a commit adds and refuses the commit until whoever commits has judged it: deleted it, or kept it with a reason. Short class and function docs pass on their own. Kept comments are remembered per clone, in `.git/keptComments`, so each comment is judged once.

It reads Lua, shell, Python, Swift, C and Objective-C. Comments are found with [tree-sitter](https://tree-sitter.github.io), so strings, heredocs, docstrings and block comments are read the way the language reads them, and a doc's type comes from the definition under it.

This folder is self-contained: it holds everything the check needs, and nothing outside it refers to its files but the hooks and the repository's `.commentCheck.json`.

## Install

It needs git, node 20 or later with npm, and a C compiler: Xcode's command line tools on macOS, `build-essential` on Linux, or Visual Studio's C++ build tools on Windows. The Swift grammar is always compiled; the other packages download a prebuilt binary and compile only when it doesn't load on your node.

To add the check to a repository:

```sh
node install.mjs /path/to/repository
```

That copies this folder to `tools/commentCheck` in the repository (name another folder as a second argument), marks the copy `linguist-vendored` in `.gitattributes` so the check skips its own files, and installs it. Commit the copy and `.gitattributes`. Everyone else working in the repository then runs, once per clone:

```sh
node tools/commentCheck/install.mjs
```

That installs tree-sitter and the grammars in `.git/commentCheck`, about 200 MB shared by every worktree of the clone, and adds a step to the clone's `pre-commit` and `post-rewrite` hooks. Running it again keeps the hooks' other steps. The check reinstalls on its own when `package-lock.json` or node's major version changes.

## Using it

`git commit` lists each unjudged comment with its id. For each one:

- Delete it, moving what it says into a name, a test, the commit message or an issue.
- Or keep it, naming its kind and why it is necessary, then commit again:

```sh
node tools/commentCheck/checkComments.mjs keep <id> <kind> "<how the project would suffer without it>"
```

The kinds a comment can be kept as are listed under it: its doc type for a doc, `fileHeader` for a file's first comment, and `outsideConstraint` for any comment.

After a rebase, the post-rewrite hook lists the comments the rewritten commits added that nobody judged; keep one with `keep --in <commit> <id> ...`. A merge commit is not checked. `git commit --no-verify` skips the check.

Files `.gitattributes` marks `linguist-vendored` or `linguist-generated` aren't checked, such as libraries copied in from elsewhere:

```
third_party/** linguist-vendored
src/parser.c linguist-generated
```

## Settings

A repository can put a `.commentCheck.json` at its root:

```json
{
  "rulesDocument": "CONTRIBUTING.md#comments",
  "languages": ["swift", "c", "objc"],
  "lengths": {
    "default": {"fileHeader": {"passUpTo": 12}},
    "swift": {"functionDoc": {"passUpTo": 5, "keepUpTo": 10}}
  }
}
```

| Setting | Holds | Default |
| --- | --- | --- |
| `rulesDocument` | The document the check sends people to, from the repository's root | This README |
| `languages` | The languages checked, from `lua`, `shell`, `python`, `swift`, `c` and `objc`; only their grammars are built | All of them |
| `lengths` | How long each type of comment may be: `default` for every language, then a language's own | The table below |

A comment's length is its lines with words; lines of only markers, such as `/**`, `*/` and a blank `///`, don't count. Each type has two lengths:

- `passUpTo`: the most lines it may have and pass without anyone judging it.
- `keepUpTo`: the most lines it may have and still be kept; `null` for no limit.

| Type | Is | `passUpTo` | `keepUpTo` |
| --- | --- | --- | --- |
| `fileHeader` | A file's first comment, under nothing but directives such as a `#!` line or an SPDX line | 0 | `null` |
| `classDoc` | A comment above a class, struct, enum, protocol, interface or type | 3 | 3 |
| `functionDoc` | A comment above a function, method, initializer or function-like macro | 3 | 3 |
| `propertyDoc` | A comment above a field, property, variable, enum case or constant, or a `///<` after one | 0 | `null` |
| `comment` | Any other comment | 0 | `null` |

A repository whose files start with a license can let its headers pass by setting `fileHeader`'s `passUpTo` to the license's length.

## Which comments are worth writing

A comment says what no name, test or commit message can, and stays true after the commit that adds it. Four kinds are worth writing:

- A file header: what the file is for, and how to run it when no runner finds it.
- A class doc: a short overview of what the class is for, in three lines or fewer.
- A function doc: what the function does and what its callers must know, such as side effects, the order calls must come in and what it returns at the edges, in three lines or fewer. A test's doc says the behavior the test holds.
- Why code that looks wrong is right because of something outside the project: a framework, a library, a platform or a protocol.

Anything else goes:

- What a value holds, or why the project's own code looks odd, goes in a name: rename the field, local or function, or split the code until it reads.
- Why the change was made, or what the code did before, goes in the commit message. A behavior a test checks needs no comment.
- A workaround for a bug: fix the bug, or file an issue.
- Code left off for a developer to switch on: delete it, or make it a debug setting.
- The next line or an annotation again in prose, labels such as `Note:`, line numbers and other details the next refactor breaks, commented-out code, and anything wrong or incomplete.

Commented-out code can't be kept. A comment is commented-out code when at least half its lines with words parse as code; a Swift, C or Objective-C doc comment, such as `///` or `/**`, is never code, so it can show an example.

## How it works

| File | Does |
| --- | --- |
| `install.mjs` | Copies the check into a repository, or installs it in a clone. |
| `checkComments.mjs` | What the hooks run: diffs the checked files, lists the unjudged comments, or records one as kept. |
| `lib/settings.mjs` | Reads `.commentCheck.json`. |
| `lib/dependencies.mjs` | Installs and builds tree-sitter and the grammars in `.git/commentCheck`, and loads them. |
| `lib/languages.mjs` | What each language's comments, directives, docs and code look like. |
| `lib/findComments.mjs` | Parses a file and lists its comments, marking docs, docstrings, commented-out code and file headers. |
| `lib/judgeComments.mjs` | Finds the comments a diff adds, gives each an id from its file and words, and decides what can be kept. |
| `lib/diffLines.mjs` | Reads the lines a `git diff -U0` adds. |
| `grammars/` | Build files that replace a grammar package's own. |

Run the tests with `npm test` in this folder.

### Adding a language

Each language is a `CommentLanguage` in `lib/languages.mjs`, listed in `LANGUAGES`. It names its grammar's npm package and extensions, and gives functions that say which comments are directives (read by a tool, such as `# noqa`), which comment lines are code, and which definitions a doc sits above. Add the grammar to `package.json` with an exact version, run `npm install --package-lock-only`, and add tests with made-up code to `tests/`.

### The grammars

Every package is pinned in `package-lock.json` with its integrity hash. `tree-sitter-swift` comes from its repository's `0.7.4-with-generated-files` release rather than npm, whose newest version, 0.7.1, misreads current Swift; `grammars/tree-sitter-swift.gyp` builds it from its generated parser, as the package's own build file regenerates the parser with the tree-sitter CLI first.

C and Objective-C are parsed before the preprocessor runs, so `#if` lines and macros the grammars can't read, such as `NS_ASSUME_NONNULL_BEGIN` and `API_AVAILABLE(...)`, are blanked before parsing.

## Licenses

The check installs these packages from npm and GitHub; each is MIT licensed, and its license is in its package.

| Package | Version |
| --- | --- |
| [tree-sitter](https://github.com/tree-sitter/node-tree-sitter) | 0.25.1 |
| [@tree-sitter-grammars/tree-sitter-lua](https://github.com/tree-sitter-grammars/tree-sitter-lua) | 0.4.1 |
| [tree-sitter-bash](https://github.com/tree-sitter/tree-sitter-bash) | 0.25.1 |
| [tree-sitter-python](https://github.com/tree-sitter/tree-sitter-python) | 0.25.0 |
| [tree-sitter-c](https://github.com/tree-sitter/tree-sitter-c) | 0.24.1 |
| [tree-sitter-objc](https://github.com/tree-sitter-grammars/tree-sitter-objc) | 3.0.2 |
| [tree-sitter-swift](https://github.com/alex-pinkus/tree-sitter-swift) | 0.7.4 |
