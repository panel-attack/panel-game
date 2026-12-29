// How each language checked writes comments and definitions, for findComments.mjs.

/**
 * @typedef {import("./findComments.mjs").SyntaxNode} SyntaxNode
 * @typedef {"classDoc" | "functionDoc" | "propertyDoc"} DocType
 */

/**
 * @typedef {object} CommentLanguage
 * @property {string} name what .commentCheck.json calls it
 * @property {string[]} extensions the file extensions read as the language
 * @property {string} grammarPackage the npm package of its tree-sitter grammar
 * @property {Set<string>} commentTypes the syntax node types of its comments
 * @property {Set<string>} statementLists the node types that hold statements and start where their first one does
 * @property {Set<string>} fileStartTypes the node types, such as a #! line, that may come before a file header
 * @property {(comment: string) => boolean} isDirective whether a comment, from its marker, is read by a tool rather than
 * a person
 * @property {(comment: string) => boolean} isDirectiveContinuation whether a comment line right under a directive's
 * carries the directive on
 * @property {(comment: string) => boolean} isBlockComment whether a comment, from its marker, opens a block comment
 * @property {(line: string) => string} stripMarkers a comment line's words, without its markers and the spaces around
 * them
 * @property {(body: string, parses: (text: string) => SyntaxNode?) => boolean} isCode whether a comment line's words
 * are code rather than prose; parses gives the root of a text's syntax tree when it parses without errors
 * @property {(node: SyntaxNode) => boolean} isAttachedToDefinition whether a node between a doc and what it documents,
 * such as an attribute, belongs to the definition
 * @property {(node: SyntaxNode) => DocType?} findDocType the kind of doc a comment above the node is, null when the
 * node defines nothing a doc describes
 * @property {(comment: string) => boolean} isDocMarked whether a comment, from its marker, is marked as a doc, as ///
 * and /** are, which makes it prose even where it shows code
 * @property {(comment: string) => boolean} isTrailingDoc whether a comment after code documents that code, as ///<
 * does a C field
 * @property {(text: string) => string} prepareSource the text to parse, the same length and lines as the file's, with
 * what the grammar can't parse blanked
 */

/** @param {string} text @param {RegExp[]} patterns @returns {boolean} */
function isMatchedByAny(text, patterns) {
  return patterns.some((pattern) => pattern.test(text));
}

/** @param {string} text */
function leaveSourceAlone(text) {
  return text;
}

const DIRECTIVES_IN_ANY_LANGUAGE = [/SPDX-License-Identifier:/, /-\*-.*-\*-/, /\bvim?:\s*set?\b/];

const LUA_BRACKETLESS_STATEMENT_WORDS = new Set(["if", "for", "while", "repeat", "local", "return"]);

/** @param {SyntaxNode} node @returns {{names: SyntaxNode[], values: SyntaxNode[]}?} */
function readLuaAssignment(node) {
  const assignment = node.type === "variable_declaration" ? node.namedChildren[0] : node;
  if (assignment?.type !== "assignment_statement") {
    return null;
  }
  const names = assignment.namedChildren.find((child) => child.type === "variable_list")?.namedChildren ?? [];
  const values = assignment.namedChildren.find((child) => child.type === "expression_list")?.namedChildren ?? [];
  return {names, values};
}

/** @param {SyntaxNode?} node @returns {boolean} whether it reads a method of a class, as Class.method does */
function isLuaMethodOfAClass(node) {
  return node?.type === "dot_index_expression" && node.namedChildren[0].type === "identifier"
    && /^[A-Z]/.test(node.namedChildren[0].text) && /^[a-z_]/.test(node.namedChildren[1].text);
}

/** @type {CommentLanguage} */
const LUA = {
  name: "lua",
  extensions: ["lua"],
  grammarPackage: "@tree-sitter-grammars/tree-sitter-lua",
  commentTypes: new Set(["comment"]),
  statementLists: new Set(["chunk", "block"]),
  fileStartTypes: new Set(["hash_bang_line"]),
  isDirective: (comment) => /^---@/.test(comment) || /^--\[=*\[@/.test(comment)
    || isMatchedByAny(comment, DIRECTIVES_IN_ANY_LANGUAGE),
  isDirectiveContinuation: (comment) => /^---(?!-)/.test(comment),
  isBlockComment: (comment) => /^--\[=*\[/.test(comment),
  stripMarkers: (line) => line.trim().replace(/^--(\[=*\[)?-*/, "").replace(/\]=*\]$/, "").trim(),
  isCode: (body, parses) => {
    const firstWord = body.match(/^[A-Za-z]+/)?.[0];
    if (!/[=({]/.test(body) && !LUA_BRACKETLESS_STATEMENT_WORDS.has(firstWord)) {
      return false;
    }
    return parses(body) !== null || parses(body + "\nend") !== null;
  },
  isAttachedToDefinition: (node) => node.type === "comment" && node.text.startsWith("---"),
  findDocType: (node) => {
    if (node.type === "function_declaration") {
      return "functionDoc";
    } else if (node.type === "comment") {
      return node.text.startsWith("---@class") ? "classDoc" : null;
    } else if (node.type === "field") {
      return node.namedChildren[node.namedChildCount - 1]?.type === "function_definition" ? "functionDoc" : null;
    }
    const assignment = readLuaAssignment(node);
    const value = assignment?.values[0];
    const name = assignment?.names[0]?.type === "identifier" ? assignment.names[0].text : "";
    if (!value) {
      return null;
    } else if (value.type === "function_definition") {
      return "functionDoc";
    } else if (value.type === "function_call" && value.namedChildren[0].text === "class") {
      return "classDoc";
    } else if (value.type === "table_constructor") {
      return /^[A-Z][a-z]/.test(name) ? "classDoc" : null;
    }
    const isMethodAlias = node.type === "assignment_statement" && assignment.names.length === 1
      && assignment.values.length === 1 && assignment.names[0].type === "dot_index_expression"
      && isLuaMethodOfAClass(value);
    return isMethodAlias ? "functionDoc" : null;
  },
  isDocMarked: () => false,
  isTrailingDoc: () => false,
  prepareSource: leaveSourceAlone,
};

/** @type {CommentLanguage} */
const SHELL = {
  name: "shell",
  extensions: ["sh", "bash"],
  grammarPackage: "tree-sitter-bash",
  commentTypes: new Set(["comment"]),
  statementLists: new Set(["program", "compound_statement", "do_group"]),
  fileStartTypes: new Set(),
  isDirective: (comment) => isMatchedByAny(comment, [/^#!/, /^#\s*shellcheck\s/, ...DIRECTIVES_IN_ANY_LANGUAGE]),
  isDirectiveContinuation: () => false,
  isBlockComment: () => false,
  stripMarkers: (line) => line.trim().replace(/^#+/, "").trim(),
  isCode: (body) => isMatchedByAny(body, [
    /^[A-Za-z_]\w*=/, /;\s*then$/, /;\s*do$/, /^fi$/, /^done$/, /^esac$/, /^else$/,
  ]),
  isAttachedToDefinition: () => false,
  findDocType: (node) => (node.type === "function_definition" ? "functionDoc" : null),
  isDocMarked: () => false,
  isTrailingDoc: () => false,
  prepareSource: leaveSourceAlone,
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
  name: "python",
  extensions: ["py"],
  grammarPackage: "tree-sitter-python",
  commentTypes: new Set(["comment"]),
  statementLists: new Set(["module", "block"]),
  fileStartTypes: new Set(),
  isDirective: (comment) => isMatchedByAny(comment, [
    /^#!/, /^#\s*-\*-/, /^#\s*noqa/, /^#\s*type:/, /^#\s*pylint:/, /^#\s*pragma/, /^#\s*fmt:/,
    ...DIRECTIVES_IN_ANY_LANGUAGE,
  ]),
  isDirectiveContinuation: () => false,
  isBlockComment: () => false,
  stripMarkers: (line) => line.trim().replace(/^#+/, "").replace(/^[rRuUbBfF]*("""|''')/, "")
    .replace(/("""|''')$/, "").trim(),
  isCode: (body) => isMatchedByAny(body, PYTHON_CODE_PATTERNS) || isPythonAssignment(body),
  isAttachedToDefinition: () => false,
  findDocType: (node) => {
    const definition = node.type === "decorated_definition" ? node.namedChildren.at(-1) : node;
    if (definition?.type === "class_definition") {
      return "classDoc";
    }
    return definition?.type === "function_definition" ? "functionDoc" : null;
  },
  isDocMarked: () => false,
  isTrailingDoc: () => false,
  prepareSource: leaveSourceAlone,
};

const C_FAMILY_DIRECTIVES = [
  /^\/[/*]\s*clang-format\s+(on|off)\b/, /\bNOLINT(NEXTLINE|BEGIN|END)?\b/, /^\/[/*]\s*IWYU\s+pragma:/,
  /^\/[/*]\s*(MARK|mark):/, /^\/[/*]\s*fall-?\s?through\b/i, /^\/[/*]\s*NOTREACHED\b/, /^\/[/*]\s*LINTED\b/,
  /\bLCOV_EXCL_(LINE|START|STOP)\b/, /^\/[/*]\s*cppcheck-suppress\b/, /^\/[/*]\s*coverity\[/,
  /^\/[/*]\s*NOSONAR\b/, /^\/\*\s*(BEGIN|END)_[A-Z_]+\s*\*\/$/, ...DIRECTIVES_IN_ANY_LANGUAGE,
];

/** @param {string} line */
function stripCFamilyMarkers(line) {
  return line.trim().replace(/^\/\/[/!]*<?/, "").replace(/^\/\*[*!]*<?/, "").replace(/\*+\/$/, "").replace(/^\*+/, "")
    .trim();
}

/** @param {string} comment */
function isCFamilyTrailingDoc(comment) {
  return /^(\/\/[/!]<|\/\*[*!]<)/.test(comment);
}

const C_PREPROCESSOR_LINE = /^#\s*(include|import|define|undef|if|ifdef|ifndef|elif|else|endif|pragma)\b/;
const LONE_BRACES = /^(\}\s*(else\b.*)?|\{)$/;
const DOC_MARKER = /^(\/\/\/(?!\/)|\/\*\*(?![*/])|\/\/!|\/\*!)/;
const C_RESERVED_WORDS = new Set(["auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else",
  "enum", "extern", "float", "for", "goto", "if", "inline", "int", "long", "register", "restrict", "return", "short",
  "signed", "sizeof", "static", "struct", "switch", "typedef", "union", "unsigned", "void", "volatile", "while"]);
const C_FAMILY_WORDS = new Set([...C_RESERVED_WORDS, "bool", "id", "self", "super", "nil", "instancetype", "nullable",
  "nonnull", "nonatomic", "atomic", "strong", "weak", "copy", "assign", "readonly", "readwrite", "in", "IBOutlet",
  "IBAction"]);
const C_NAME_TYPES = ["identifier", "type_identifier", "field_identifier"];
const SWIFT_WORDS = new Set(["let", "var", "func", "return", "if", "else", "guard", "in", "for", "while", "repeat",
  "switch", "case", "default", "break", "continue", "try", "await", "throw", "throws", "rethrows", "async", "static",
  "class", "struct", "enum", "protocol", "extension", "import", "public", "private", "internal", "fileprivate", "open",
  "final", "override", "mutating", "lazy", "weak", "unowned", "some", "any", "is", "as", "where", "init", "self",
  "Self", "super", "inout", "typealias", "defer", "do", "catch", "nil", "true", "false", "get", "set"]);

/**
 * @param {string} body a comment line's words
 * @param {Set<string>} keywords the language's keywords and the words its declarations stack, such as static const
 * @returns {boolean} whether three words other than keywords come in a row, as in prose and seldom in code
 */
function hasRunOfWords(body, keywords) {
  for (const run of body.match(/[A-Za-z_][\w']*(?:[ \t]+[A-Za-z_][\w']*)+/g) ?? []) {
    let wordsInARow = 0;
    for (const word of run.split(/[ \t]+/)) {
      wordsInARow = keywords.has(word) ? 0 : wordsInARow + 1;
      if (wordsInARow >= 3) {
        return true;
      }
    }
  }
  return false;
}

/**
 * @param {string} body
 * @param {(text: string) => SyntaxNode?} parses
 * @returns {boolean} whether a C or Objective-C comment line is a statement or declaration rather than prose
 */
function isCFamilyCode(body, parses) {
  body = body.replace(/\s*\/[/*].*$/, "");
  if (hasRunOfWords(body.replace(/^#\s*\w+/, ""), C_FAMILY_WORDS)) {
    return false;
  } else if (C_PREPROCESSOR_LINE.test(body) || LONE_BRACES.test(body)) {
    return true;
  } else if (!/[;{}=()[\]]/.test(body) || !/[;{})\]]$/.test(body)) {
    return false;
  }
  // the grammars take a reserved word for a name, as in a < const > b, which C never does
  const parsesAsC = (code) => {
    const root = parses(code);
    return root !== null && !root.descendantsOfType(C_NAME_TYPES).some((name) => C_RESERVED_WORDS.has(name.text));
  };
  return parsesAsC(body) || parsesAsC(`void f(void) {\n${body}\n}`) || parsesAsC(`void f(void) {\n${body}\n}}`)
    || parsesAsC(`void f(void) {{\n${body}\n}`);
}

const C_ATTRIBUTES = new Set(["attribute_specifier", "attribute_declaration", "availability_attribute_specifier",
  "ms_declspec_modifier"]);

/** @param {SyntaxNode?} declarator @returns {boolean} whether the declarator, or one it wraps, declares a function */
function isFunctionDeclarator(declarator) {
  for (let node = declarator; node; node = node.childForFieldName("declarator")) {
    if (node.type === "function_declarator") {
      return true;
    }
  }
  return false;
}

const C_TYPES = new Set(["type_definition", "struct_specifier", "union_specifier", "enum_specifier"]);
const OBJC_TYPES = new Set(["class_interface", "class_implementation", "protocol_declaration"]);
const OBJC_METHODS = new Set(["method_declaration", "method_definition"]);

/** @param {SyntaxNode} node @returns {DocType?} */
function findCFamilyDocType(node) {
  if (node.type === "function_definition" || node.type === "preproc_function_def" || OBJC_METHODS.has(node.type)) {
    return "functionDoc";
  } else if (C_TYPES.has(node.type) || OBJC_TYPES.has(node.type)) {
    return "classDoc";
  } else if (["field_declaration", "enumerator", "preproc_def", "property_declaration"].includes(node.type)) {
    return "propertyDoc";
  } else if (node.type === "declaration") {
    const declarators = node.childrenForFieldName("declarator");
    if (declarators.some(isFunctionDeclarator)) {
      return "functionDoc";
    }
    const type = node.childForFieldName("type");
    return type && C_TYPES.has(type.type) && type.childForFieldName("body") ? "classDoc" : "propertyDoc";
  } else if (node.type === "implementation_definition" && node.namedChildCount === 1) {
    return findCFamilyDocType(node.namedChildren[0]);
  }
  return null;
}

// The grammars parse C as written, before the preprocessor runs, so these blank what they can't parse, which otherwise
// turns the rest of a file into errors: the lines of #if and its kin, whose branches each hold part of a definition;
// Apple's enum macros; a line of one capitalized macro, such as NS_ASSUME_NONNULL_BEGIN; attribute macros, such as
// API_AVAILABLE(ios(13)); and an export macro before a function's type, such as LUA_API in LUA_API int f(void)
const CONDITIONAL_LINE = /^[ \t]*#[ \t]*(if|ifdef|ifndef|elif|elifdef|elifndef|else|endif)\b([^\n]*\\\n)*[^\n]*$/gm;
const ENUM_MACRO = /\b(typedef[ \t]+)?(NS|CF)_(ENUM|OPTIONS|CLOSED_ENUM|ERROR_ENUM)[ \t]*\([ \t]*[^,()\n]+,[ \t]*(\w+)[ \t]*\)/g;
const BARE_MACRO_LINE = /^[ \t]*[A-Z_][A-Z0-9_]*[ \t]*(\([^()\n]*\))?[ \t]*$/gm;
const ATTRIBUTE_MACRO = /\b(API_|NS_|CF_|__API_|__OSX_|__IOS_|__TVOS_|__WATCHOS_|SWIFT_|__attribute__|__deprecated|UI_APPEARANCE_SELECTOR|FOUNDATION_EXPORT|FOUNDATION_EXTERN|UIKIT_EXTERN|OBJC_EXPORT)\w*/g;
const EXPORT_MACRO = /^([ \t]*)([A-Z][A-Z0-9_]*)(?=[ \t]+(?:[A-Za-z_]\w*[ \t*]+)+\**[A-Za-z_]\w*[ \t]*\()/gm;
const LONGEST_MACRO_ARGUMENTS = 2000;

/** @param {string} text @returns {string} spaces in place of the text, keeping its line breaks */
function blank(text) {
  return text.replace(/[^\n]/g, " ");
}

/**
 * @param {string} text
 * @param {number} open the index of an opening parenthesis
 * @returns {number} the index past its closing one, or -1 when a comment or the end comes first
 */
function findClosingParenthesis(text, open) {
  let depth = 0;
  for (let index = open; index < text.length && index < open + LONGEST_MACRO_ARGUMENTS; index++) {
    const character = text[index];
    if (character === "\"") {
      index = text.indexOf("\"", index + 1);
      while (index > 0 && text[index - 1] === "\\") {
        index = text.indexOf("\"", index + 1);
      }
      if (index < 0) {
        return -1;
      }
    } else if (text.startsWith("/*", index) || text.startsWith("//", index)) {
      return -1;
    } else if (character === "(") {
      depth++;
    } else if (character === ")" && --depth === 0) {
      return index + 1;
    }
  }
  return -1;
}

/** @param {string} text @returns {string} the text with the macros blanked */
function prepareCFamilySource(text) {
  let prepared = text.replace(CONDITIONAL_LINE, blank)
    .replace(ENUM_MACRO, (macro, _typedef, _prefix, _kind, name) => `enum ${name}`.padEnd(macro.length))
    .replace(BARE_MACRO_LINE, blank)
    .replace(EXPORT_MACRO, (_match, indent, macro) => indent + blank(macro));
  let blanked = "";
  let copiedUpTo = 0;
  for (const match of prepared.matchAll(ATTRIBUTE_MACRO)) {
    if (match.index < copiedUpTo) {
      continue;
    }
    let end = match.index + match[0].length;
    const open = prepared.slice(end).search(/\S/) + end;
    if (prepared[open] === "(") {
      const close = findClosingParenthesis(prepared, open);
      if (close < 0) {
        continue;
      }
      end = close;
    }
    blanked += prepared.slice(copiedUpTo, match.index) + blank(prepared.slice(match.index, end));
    copiedUpTo = end;
  }
  return blanked + prepared.slice(copiedUpTo);
}

/** @type {Omit<CommentLanguage, "name" | "extensions" | "grammarPackage" | "isCode">} */
const C_FAMILY = {
  commentTypes: new Set(["comment"]),
  statementLists: new Set(["translation_unit"]),
  fileStartTypes: new Set(),
  isDirective: (comment) => isMatchedByAny(comment, C_FAMILY_DIRECTIVES),
  isDirectiveContinuation: () => false,
  isBlockComment: (comment) => comment.startsWith("/*"),
  stripMarkers: stripCFamilyMarkers,
  isAttachedToDefinition: (node) => C_ATTRIBUTES.has(node.type),
  findDocType: findCFamilyDocType,
  isDocMarked: (comment) => DOC_MARKER.test(comment),
  isTrailingDoc: isCFamilyTrailingDoc,
  prepareSource: prepareCFamilySource,
};

/** @type {CommentLanguage} */
const C = {...C_FAMILY, name: "c", extensions: ["c", "h"], grammarPackage: "tree-sitter-c", isCode: isCFamilyCode};

/** @type {CommentLanguage} */
const OBJECTIVE_C = {
  ...C_FAMILY,
  name: "objc",
  extensions: ["m", "h"],
  grammarPackage: "tree-sitter-objc",
  isCode: (body, parses) => /^\[.*\];$/.test(body) || isCFamilyCode(body, parses),
};

const SWIFT_DIRECTIVES = [
  /^\/\/\s*swiftlint:/, /^\/\/\s*swift-format-ignore/, /^\/\/\s*swiftformat:/, /^\/\/\s*sourcery:/,
  /^\/\/\s*periphery:/, /^\/\/\s*swift-tools-version:/, /^\/\/\s*(MARK|mark):/, /^#!/, ...DIRECTIVES_IN_ANY_LANGUAGE,
];
const SWIFT_STATEMENT_START = /^(let|var|func|if|guard|return|import|for|while|switch|case|class|struct|enum|extension|protocol|defer|try|await|throw|self\.|super\.|@)\b/;

/**
 * @param {string} body
 * @param {(text: string) => SyntaxNode?} parses
 * @returns {boolean} whether a Swift comment line is a statement or declaration rather than prose
 */
function isSwiftCode(body, parses) {
  body = body.replace(/\s*\/[/*].*$/, "");
  if (hasRunOfWords(body, SWIFT_WORDS)) {
    return false;
  } else if (LONE_BRACES.test(body)) {
    return true;
  } else if (!SWIFT_STATEMENT_START.test(body) && !/[=({}[]/.test(body)) {
    return false;
  }
  return [body, `${body}\n}`, `func f() {\n${body}\n}`, `func f() {\n${body}\n}}`]
    .some((code) => parses(code) !== null);
}

const SWIFT_TYPES = new Set(["class_declaration", "protocol_declaration", "typealias_declaration",
  "associatedtype_declaration"]);
const SWIFT_FUNCTIONS = new Set(["function_declaration", "init_declaration", "deinit_declaration",
  "subscript_declaration", "protocol_function_declaration", "macro_declaration", "operator_declaration"]);
const SWIFT_PROPERTIES = new Set(["property_declaration", "protocol_property_declaration", "enum_entry"]);

/** @type {CommentLanguage} */
const SWIFT = {
  name: "swift",
  extensions: ["swift"],
  grammarPackage: "tree-sitter-swift",
  commentTypes: new Set(["comment", "multiline_comment"]),
  statementLists: new Set(["source_file", "statements"]),
  fileStartTypes: new Set(["shebang_line"]),
  isDirective: (comment) => isMatchedByAny(comment, SWIFT_DIRECTIVES),
  isDirectiveContinuation: () => false,
  isBlockComment: (comment) => comment.startsWith("/*"),
  stripMarkers: stripCFamilyMarkers,
  isCode: isSwiftCode,
  isAttachedToDefinition: () => false,
  findDocType: (node) => {
    if (SWIFT_TYPES.has(node.type)) {
      return "classDoc";
    } else if (SWIFT_FUNCTIONS.has(node.type)) {
      return "functionDoc";
    }
    return SWIFT_PROPERTIES.has(node.type) ? "propertyDoc" : null;
  },
  isDocMarked: (comment) => DOC_MARKER.test(comment),
  isTrailingDoc: () => false,
  prepareSource: leaveSourceAlone,
};

export const LANGUAGES = [LUA, SHELL, PYTHON, SWIFT, C, OBJECTIVE_C];

const OBJECTIVE_C_IN_A_HEADER = /^\s*(@interface|@protocol|@class|@import|#import)\b/m;

/**
 * @param {string} path
 * @param {string} text
 * @param {CommentLanguage[]} languages the languages checked
 * @returns {CommentLanguage?} the language the file is read as, null when none checked reads it. A .h file is
 * Objective-C when it uses its syntax, else C
 */
export function findLanguage(path, text, languages) {
  const extension = path.match(/\.(\w+)$/)?.[1];
  const readers = languages.filter((language) => language.extensions.includes(extension));
  if (readers.length > 1) {
    return readers.find((language) => (language === OBJECTIVE_C) === OBJECTIVE_C_IN_A_HEADER.test(text)) ?? null;
  }
  return readers[0] ?? null;
}

/** @param {CommentLanguage[]} languages @returns {string[]} every file extension one of the languages is read for */
export function listExtensions(languages) {
  return [...new Set(languages.flatMap((language) => language.extensions))];
}
