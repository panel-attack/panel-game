// Finds the comments of a file with tree-sitter.
import { findLanguage } from "./languages.mjs";
import { loadTreeSitter } from "./dependencies.mjs";

/**
 * @typedef {any} SyntaxNode a tree-sitter node
 * @typedef {import("./languages.mjs").CommentLanguage} CommentLanguage
 * @typedef {import("./languages.mjs").DocType} DocType
 */

/**
 * @typedef {object} FoundComment
 * @property {string} path the file, from the repository's root
 * @property {string} language the name of the file's language
 * @property {number} line the comment's first line, counted from 1
 * @property {string[]} lines the comment's lines, the first from its marker, without the code before it
 * @property {boolean} isOnItsOwnLines whether no code shares the comment's lines
 * @property {boolean} isDocstring whether it is a Python triple-quoted string standing as a statement
 * @property {DocType?} docType the kind of doc it is when it documents a definition, null when it isn't a doc
 * @property {boolean} isCode whether it is commented-out code
 * @property {boolean} isAtFileStart whether nothing but directives comes before it in the file
 * @property {number} textLineCount how many of its lines hold words, besides markers
 */

/** @param {SyntaxNode} node @returns {boolean} whether it is a triple-quoted Python string standing as a statement */
function isTripleQuotedStatement(node) {
  if (node.type !== "expression_statement" || node.namedChildCount !== 1 || node.namedChildren[0].type !== "string") {
    return false;
  }
  return /^[rRuUbBfF]*('''|""")/.test(node.namedChildren[0].text);
}

/** @param {SyntaxNode} node @returns {DocType?} the doc it is when it is the first statement in a definition's body */
function findDocstringType(node) {
  const body = node.parent;
  if (body?.type !== "block" || body.namedChildren[0]?.startIndex !== node.startIndex) {
    return null;
  } else if (body.parent?.type === "class_definition") {
    return "classDoc";
  }
  return body.parent?.type === "function_definition" ? "functionDoc" : null;
}

/** @param {SyntaxNode} node @returns {boolean} */
function isInsideAString(node) {
  for (let ancestor = node.parent; ancestor; ancestor = ancestor.parent) {
    if (ancestor.type === "string") {
      return true;
    }
  }
  return false;
}

/** Finds comments with tree-sitter grammars, which load once */
export class CommentFinder {
  /**
   * @param {any} Parser
   * @param {Map<string, any>} grammars by npm package
   * @param {CommentLanguage[]} languages the languages it reads
   */
  constructor(Parser, grammars, languages) {
    this.parser = new Parser();
    this.grammars = grammars;
    this.languages = languages;
  }

  /**
   * @param {CommentLanguage[]} languages
   * @returns {Promise<CommentFinder>} a finder for the languages, installing their grammars first if needed
   */
  static async load(languages) {
    const {Parser, grammars} = await loadTreeSitter([...new Set(languages.map((language) => language.grammarPackage))]);
    return new CommentFinder(Parser, grammars, languages);
  }

  /** @param {string} path @param {string} text @returns {CommentLanguage?} the language it reads the file as */
  findLanguage(path, text) {
    return findLanguage(path, text, this.languages);
  }

  /** @param {CommentLanguage} language @param {string} text */
  parse(language, text) {
    this.parser.setLanguage(this.grammars.get(language.grammarPackage));
    return this.parser.parse((index) => text.slice(index, index + 65536));
  }

  /**
   * Returns the file's comments other than directives: each docstring, each comment after code, each block comment,
   * and each run of comment lines on their own lines. Writes a warning to standard error when the file doesn't parse
   * @param {string} path
   * @param {string} text
   * @returns {FoundComment[]}
   */
  findComments(path, text) {
    const language = this.findLanguage(path, text);
    if (!language) {
      return [];
    }
    const prepared = language.prepareSource(text);
    const tree = this.parse(language, prepared);
    const lines = text.split("\n");
    const preparedLines = prepared.split("\n");
    const lineStarts = [0];
    for (const line of lines) {
      lineStarts.push(lineStarts[lineStarts.length - 1] + line.length + 1);
    }
    if (tree.rootNode.hasError) {
      const error = tree.rootNode.descendantsOfType("ERROR")[0] ?? tree.rootNode;
      process.stderr.write(`comments: ${path}:${error.startPosition.row + 1} doesn't parse, so comments near it may be `
        + "misjudged\n");
    }
    const parses = (/** @type {string} */ code) => {
      const root = this.parse(language, code).rootNode;
      return root.hasError ? null : root;
    };
    const firstCodeIndex = tree.rootNode.children.find((child) => !language.commentTypes.has(child.type)
      && !language.fileStartTypes.has(child.type))?.startIndex ?? Infinity;

    /** @param {number} row @returns {boolean} whether prepareSource blanked the whole row */
    const isBlanked = (row) => /\S/.test(lines[row] ?? "") && !/\S/.test(preparedLines[row]);

    /** @param {number} row @returns {SyntaxNode?} the largest node starting where the row's text does */
    const findNodeStartingRow = (row) => {
      const textStart = preparedLines[row]?.search(/\S/) ?? -1;
      if (textStart < 0) {
        return null;
      }
      const textIndex = lineStarts[row] + textStart;
      // tree-sitter can answer an empty range with the root rather than the node starting there
      let node = tree.rootNode.descendantForIndex(textIndex, textIndex + 1);
      while (node.parent && !language.statementLists.has(node.parent.type) && node.parent.startIndex === node.startIndex) {
        node = node.parent;
      }
      return node;
    };

    /** @param {SyntaxNode} node @returns {boolean} */
    const isAttached = (node) => language.isAttachedToDefinition(node)
      || (language.commentTypes.has(node.type) && language.isDirective(node.text));

    /** @param {number} lastRow @returns {DocType?} the doc a comment ending on the row is, from what is under it */
    const findDocTypeBelow = (lastRow) => {
      let row = lastRow + 1;
      while (isBlanked(row)) {
        row++;
      }
      for (let node = findNodeStartingRow(row); node; node = findNodeStartingRow(row)) {
        const docType = language.findDocType(node);
        if (docType) {
          return docType;
        } else if (!isAttached(node)) {
          return null;
        }
        row = node.endPosition.row + 1;
        while (isBlanked(row)) {
          row++;
        }
      }
      return null;
    };

    /** @type {(FoundComment & {codeLineCount: number})[]} */
    const comments = [];
    let run = null;
    let lastDirectiveRow = -2;
    const finishRun = () => {
      if (run) {
        comments.push(run);
        run = null;
      }
    };
    const startComment = (row, isOnItsOwnLines, startIndex, firstLine) => ({
      path, language: language.name, line: row + 1, lines: [], isOnItsOwnLines, isDocstring: false,
      isDocMarked: language.isDocMarked(firstLine), docType: null,
      isCode: false, isAtFileStart: comments.length === 0 && run === null && startIndex <= firstCodeIndex,
      textLineCount: 0, codeLineCount: 0,
    });
    const addLine = (comment, line) => {
      comment.lines.push(line.trimEnd());
      const body = language.stripMarkers(line);
      if (/\w/.test(body)) {
        comment.textLineCount++;
        if (!comment.isDocstring && !comment.isDocMarked && language.isCode(body, parses)) {
          comment.codeLineCount++;
        }
      }
    };

    const visit = (node) => {
      if (language.name === "python" && isTripleQuotedStatement(node)) {
        finishRun();
        const docstring = startComment(node.startPosition.row, true, node.startIndex, "");
        docstring.isDocstring = true;
        docstring.docType = findDocstringType(node);
        for (let row = node.startPosition.row; row <= node.endPosition.row; row++) {
          addLine(docstring, lines[row].trim());
        }
        comments.push(docstring);
        return;
      } else if (language.commentTypes.has(node.type) && !isInsideAString(node)) {
        const row = node.startPosition.row;
        const column = node.startIndex - lineStarts[row];
        const comment = lines[row].slice(column);
        const isOnItsOwnLine = lines[row].slice(0, column).trim() === "";
        const isAboveInRun = run !== null && run.line - 1 + run.lines.length === row;
        const isRightUnderADirective = isOnItsOwnLine && lastDirectiveRow === row - 1;
        if (language.isDirective(comment) || (isRightUnderADirective && language.isDirectiveContinuation(comment))) {
          finishRun();
          lastDirectiveRow = isOnItsOwnLine ? row : -2;
          return;
        }
        if (language.isBlockComment(comment)) {
          finishRun();
          const block = startComment(row, isOnItsOwnLine, node.startIndex, comment);
          addLine(block, node.endPosition.row === row ? node.text : comment);
          for (let blockRow = row + 1; blockRow <= node.endPosition.row; blockRow++) {
            addLine(block, lines[blockRow]);
          }
          if (!isOnItsOwnLine && language.isTrailingDoc(comment)) {
            block.docType = "propertyDoc";
          }
          comments.push(block);
        } else if (isOnItsOwnLine && isAboveInRun) {
          addLine(run, comment);
        } else {
          finishRun();
          run = startComment(row, isOnItsOwnLine, node.startIndex, comment);
          addLine(run, comment);
          if (!isOnItsOwnLine) {
            if (language.isTrailingDoc(comment)) {
              run.docType = "propertyDoc";
            }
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
    return comments.map(({codeLineCount, isDocMarked, ...comment}) => {
      comment.isCode = codeLineCount > 0 && codeLineCount * 2 >= comment.textLineCount;
      if (!comment.isDocstring && comment.isOnItsOwnLines && !comment.isCode) {
        comment.docType = findDocTypeBelow(comment.line - 1 + comment.lines.length - 1);
      }
      return comment;
    });
  }
}
