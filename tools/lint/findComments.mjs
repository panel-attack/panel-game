// Lists the comments of Lua, shell and Python files with tree-sitter, for CommentLint.lua.
//   node tools/lint/findComments.mjs < files
// Each file on standard input is its path, a line with its length in bytes, then its text. Each comment found is
// written as comment<TAB>path<TAB>first line<TAB>flags<TAB>line count, then its lines from its marker. The flags are
// o for on its own lines, s for docstring, d for class or function doc, c for commented-out code, f for at the file's
// start. Directives such as annotations are left out. The output ends with a line saying end.
import { readFileSync } from "node:fs";
import { Parser, Language } from "./treeSitter/web-tree-sitter.js";

/** @typedef {import("./treeSitter/web-tree-sitter.js").Node} Node */

const grammarDirectory = new URL("./treeSitter/", import.meta.url);

/** @param {string} name @returns {Promise<Language>} */
function loadGrammar(name) {
  return Language.load(readFileSync(new URL(`tree-sitter-${name}.wasm`, grammarDirectory)));
}

/** @param {string} text @param {RegExp[]} patterns @returns {boolean} whether any of the patterns matches the text */
function isMatchedByAny(text, patterns) {
  return patterns.some((pattern) => pattern.test(text));
}

await Parser.init();
const parser = new Parser();
const luaGrammar = await loadGrammar("lua");

/** @param {string} text @returns {boolean} whether the text parses as Lua, or as the start of a block */
function isLua(text) {
  parser.setLanguage(luaGrammar);
  return !parser.parse(text).rootNode.hasError || !parser.parse(text + "\nend").rootNode.hasError;
}

/** @param {Node} node @returns {{names: Node[], values: Node[]}?} */
function readLuaAssignment(node) {
  const assignment = node.type === "variable_declaration" ? node.namedChildren[0] : node;
  if (assignment?.type !== "assignment_statement") {
    return null;
  }
  const names = assignment.namedChildren.find((child) => child.type === "variable_list")?.namedChildren ?? [];
  const values = assignment.namedChildren.find((child) => child.type === "expression_list")?.namedChildren ?? [];
  return {names, values};
}

/** @param {Node?} node @returns {boolean} whether it reads a method of a class, as Class.method does */
function isLuaMethodOfAClass(node) {
  return node?.type === "dot_index_expression" && node.namedChildren[0].type === "identifier"
    && /^[A-Z]/.test(node.namedChildren[0].text) && /^[a-z_]/.test(node.namedChildren[1].text);
}

/**
 * How a language writes comments and definitions
 * @typedef {object} CommentLanguage
 * @property {Language} grammar
 * @property {string} marker what starts a line comment
 * @property {(comment: string) => boolean} isDirective whether a comment, from its marker, is read by a tool rather than
 * a person
 * @property {(comment: string) => boolean} isDirectiveContinuation whether a comment line right under a directive's
 * carries the directive on
 * @property {(comment: string) => boolean} isBlockComment whether a comment, from its marker, opens a block comment
 * @property {(body: string) => boolean} isCode whether a comment line's words after its marker are a statement rather
 * than prose
 * @property {(node: Node) => boolean} isAttachedToDefinition whether a node between a doc and what it documents, such
 * as an annotation, belongs to the definition
 * @property {(node: Node) => boolean} isDefinition whether a node is a class, a module's table or a function
 */

const LUA_BRACKETLESS_STATEMENT_WORDS = new Set(["if", "for", "while", "repeat", "local", "return"]);

/** @type {CommentLanguage} */
const LUA = {
  grammar: luaGrammar,
  marker: "--",
  isDirective: (comment) => /^---@/.test(comment) || /^--\[=*\[@/.test(comment),
  isDirectiveContinuation: (comment) => /^---(?!-)/.test(comment),
  isBlockComment: (comment) => /^--\[=*\[/.test(comment),
  isCode: (body) => {
    const firstWord = body.match(/^[A-Za-z]+/)?.[0];
    if (!/[=({]/.test(body) && !LUA_BRACKETLESS_STATEMENT_WORDS.has(firstWord)) {
      return false;
    }
    return isLua(body);
  },
  isAttachedToDefinition: (node) => node.type === "comment" && node.text.startsWith("---"),
  isDefinition: (node) => {
    if (node.type === "function_declaration" || (node.type === "comment" && node.text.startsWith("---@class"))) {
      return true;
    } else if (node.type === "field") {
      return node.namedChildren[node.namedChildCount - 1]?.type === "function_definition";
    }
    const assignment = readLuaAssignment(node);
    const value = assignment?.values[0];
    const name = assignment?.names[0]?.type === "identifier" ? assignment.names[0].text : "";
    if (!value) {
      return false;
    } else if (value.type === "function_definition") {
      return true;
    } else if (value.type === "function_call" && value.namedChildren[0].text === "class") {
      return true;
    } else if (value.type === "table_constructor") {
      return /^[A-Z][a-z]/.test(name);
    }
    return node.type === "assignment_statement" && assignment.names.length === 1 && assignment.values.length === 1
      && assignment.names[0].type === "dot_index_expression" && isLuaMethodOfAClass(value);
  },
};

/** @type {CommentLanguage} */
const SHELL = {
  grammar: await loadGrammar("bash"),
  marker: "#",
  isDirective: (comment) => isMatchedByAny(comment, [/^#!/, /^#\s*shellcheck\s/]),
  isDirectiveContinuation: () => false,
  isBlockComment: () => false,
  isCode: (body) => isMatchedByAny(body, [
    /^[A-Za-z_]\w*=/, /;\s*then$/, /;\s*do$/, /^fi$/, /^done$/, /^esac$/, /^else$/,
  ]),
  isAttachedToDefinition: () => false,
  isDefinition: (node) => node.type === "function_definition",
};

const PYTHON_CODE_PATTERNS = [
  /^import\s+[\w.]+$/, /^import\s+[\w.]+\s+as\s+\w+$/, /^from\s+[\w.]+\s+import\s/, /^def\s+\w+\s*\(.*:$/,
  /^class\s+\w+.*:$/, /^if\s.*:$/, /^elif\s.*:$/, /^else:$/, /^while\s.*:$/, /^for\s.*:$/, /^with\s.*:$/, /^try:$/,
  /^except.*:$/, /^finally:$/, /^[A-Za-z_][\w.]*\(.*\)$/,
];

/** @param {string} body @returns {boolean} whether it assigns a value with no two words in a row as prose has */
function isPythonAssignment(body) {
  const value = body.match(/^[A-Za-z_][\w.]*\s*=\s*([^=\s].*)$/)?.[1];
  return value !== undefined && !/[A-Za-z0-9]\s+[A-Za-z]/.test(value);
}

/** @type {CommentLanguage} */
const PYTHON = {
  grammar: await loadGrammar("python"),
  marker: "#",
  isDirective: (comment) => isMatchedByAny(comment, [
    /^#!/, /^#\s*-\*-/, /^#\s*noqa/, /^#\s*type:/, /^#\s*pylint:/, /^#\s*pragma/, /^#\s*fmt:/,
  ]),
  isDirectiveContinuation: () => false,
  isBlockComment: () => false,
  isCode: (body) => isMatchedByAny(body, PYTHON_CODE_PATTERNS) || isPythonAssignment(body),
  isAttachedToDefinition: () => false,
  isDefinition: (node) => ["function_definition", "class_definition", "decorated_definition"].includes(node.type),
};

const LANGUAGES_BY_EXTENSION = {lua: LUA, sh: SHELL, py: PYTHON};
const STATEMENT_LISTS = new Set(["chunk", "block", "program", "module", "compound_statement", "do_group"]);

/** @param {Node} node @returns {boolean} whether it is a triple-quoted Python string standing as a statement */
function isTripleQuotedStatement(node) {
  if (node.type !== "expression_statement" || node.namedChildCount !== 1 || node.namedChildren[0].type !== "string") {
    return false;
  }
  return /^[rRuUbBfF]*('''|""")/.test(node.namedChildren[0].text);
}

/** @param {Node} node @returns {boolean} whether it is the first statement in a class's or function's body */
function isFirstInADefinition(node) {
  const body = node.parent;
  return body?.type === "block" && body.namedChildren[0]?.startIndex === node.startIndex
    && ["function_definition", "class_definition"].includes(body.parent?.type);
}

/** @param {Node} node @returns {boolean} */
function isInsideAString(node) {
  for (let ancestor = node.parent; ancestor; ancestor = ancestor.parent) {
    if (ancestor.type === "string") {
      return true;
    }
  }
  return false;
}

/**
 * Returns the file's comments: each docstring, each comment after code, each block comment, and each run of comment
 * lines on their own lines, other than directives
 * @param {string} path
 * @param {string} text
 */
function findComments(path, text) {
  const language = LANGUAGES_BY_EXTENSION[path.match(/\.(\w+)$/)?.[1]];
  if (!language) {
    return [];
  }
  parser.setLanguage(language.grammar);
  const tree = parser.parse(text);
  const lines = text.split("\n");
  const lineStarts = [0];
  for (const line of lines) {
    lineStarts.push(lineStarts[lineStarts.length - 1] + line.length + 1);
  }
  if (tree.rootNode.hasError) {
    const error = tree.rootNode.descendantsOfType("ERROR")[0] ?? tree.rootNode;
    const where = `${path}:${error.startPosition.row + 1}`;
    process.stderr.write(`comments: ${where} doesn't parse, so comments near it may be missed\n`);
  }

  /** @param {number} row @returns {Node?} the largest statement or expression starting where the row's text does */
  const findNodeStartingRow = (row) => {
    const textStart = lines[row]?.search(/\S/) ?? -1;
    if (textStart < 0) {
      return null;
    }
    let node = tree.rootNode.descendantForIndex(lineStarts[row] + textStart);
    while (node.parent && !STATEMENT_LISTS.has(node.parent.type) && node.parent.startIndex === node.startIndex) {
      node = node.parent;
    }
    return node;
  };

  /** @param {number} lastRow @returns {boolean} whether the lines under it, past any annotations, start a definition */
  const isAboveADefinition = (lastRow) => {
    let row = lastRow + 1;
    for (let node = findNodeStartingRow(row); node; node = findNodeStartingRow(row)) {
      if (language.isDefinition(node)) {
        return true;
      } else if (!language.isAttachedToDefinition(node)) {
        return false;
      }
      row = node.endPosition.row + 1;
    }
    return false;
  };

  /** @param {string} comment from its marker @returns {boolean} whether it is a statement, or the first line of one */
  const isCodeLine = (comment) => {
    const markerRun = new RegExp(`^${language.marker.replace(/[^\w]/g, "\\$&")}${language.marker[0]}*\\s*`);
    return language.isCode(comment.replace(markerRun, ""));
  };

  const comments = [];
  let run = null;
  let lastDirectiveRow = -2;
  const finishRun = () => {
    if (run) {
      comments.push(run);
      run = null;
    }
  };
  const startComment = (row, isOnItsOwnLines) => ({
    row, lines: [], isOnItsOwnLines, isDocstring: false, isDoc: false, isCode: false,
    isAtFileStart: row === 0 || (row === 1 && lines[0].startsWith("#!")),
  });
  const addLine = (comment, line) => {
    comment.lines.push(line.trimEnd());
    comment.isCode = comment.isCode || isCodeLine(line);
  };

  const visit = (node) => {
    if (isTripleQuotedStatement(node)) {
      finishRun();
      const docstring = startComment(node.startPosition.row, true);
      docstring.isDocstring = true;
      docstring.isDoc = isFirstInADefinition(node);
      for (let row = node.startPosition.row; row <= node.endPosition.row; row++) {
        docstring.lines.push(lines[row].trim());
      }
      comments.push(docstring);
      return;
    } else if (node.type === "comment" && !isInsideAString(node)) {
      const row = node.startPosition.row;
      const column = node.startIndex - lineStarts[row];
      const comment = lines[row].slice(column);
      const isOnItsOwnLine = lines[row].slice(0, column).trim() === "";
      const isAboveInRun = run !== null && run.row + run.lines.length === row;
      const isRightUnderADirective = isOnItsOwnLine && lastDirectiveRow === row - 1;
      if (language.isDirective(comment) || (isRightUnderADirective && language.isDirectiveContinuation(comment))) {
        finishRun();
        lastDirectiveRow = isOnItsOwnLine ? row : -2;
        return;
      }
      if (language.isBlockComment(comment)) {
        finishRun();
        const block = startComment(row, isOnItsOwnLine);
        addLine(block, comment);
        for (let blockRow = row + 1; blockRow <= node.endPosition.row; blockRow++) {
          addLine(block, lines[blockRow]);
        }
        comments.push(block);
      } else if (isOnItsOwnLine && isAboveInRun) {
        addLine(run, comment);
      } else {
        finishRun();
        run = startComment(row, isOnItsOwnLine);
        addLine(run, comment);
        if (!isOnItsOwnLine) {
          finishRun();
        }
      }
      return;
    }
    for (const child of node.children) {
      visit(child);
    }
  };
  visit(tree.rootNode);
  finishRun();
  for (const comment of comments) {
    if (!comment.isDocstring && comment.isOnItsOwnLines && !comment.isCode) {
      comment.isDoc = isAboveADefinition(comment.row + comment.lines.length - 1);
    }
  }
  return comments;
}

const input = readFileSync(0);
const output = [];
let position = 0;
while (position < input.length) {
  const pathEnd = input.indexOf(10, position);
  const lengthEnd = input.indexOf(10, pathEnd + 1);
  const path = input.toString("utf8", position, pathEnd);
  const length = Number(input.toString("utf8", pathEnd + 1, lengthEnd));
  const text = input.toString("utf8", lengthEnd + 1, lengthEnd + 1 + length);
  position = lengthEnd + 1 + length;
  for (const comment of findComments(path, text)) {
    const flags = [
      comment.isOnItsOwnLines && "o", comment.isDocstring && "s", comment.isDoc && "d", comment.isCode && "c",
      comment.isAtFileStart && "f",
    ].filter(Boolean).join("");
    output.push(`comment\t${path}\t${comment.row + 1}\t${flags}\t${comment.lines.length}`, ...comment.lines);
  }
}
output.push("end");
process.stdout.write(output.join("\n") + "\n");
