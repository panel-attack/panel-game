// Reads a repository's .commentCheck.json, which sets how long each type of comment may be in each language.
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { LANGUAGES } from "./languages.mjs";

export const SETTINGS_FILE = ".commentCheck.json";

/** The types of comment whose length is set: a doc above a definition, a file's first comment, or any other */
export const COMMENT_TYPES = ["fileHeader", "classDoc", "functionDoc", "propertyDoc", "comment"];

/**
 * @typedef {object} Length how many lines of words a comment of one type may have
 * @property {number} passUpTo the most it may have and pass without anyone judging it
 * @property {number?} keepUpTo the most it may have and still be kept; null for no limit
 */

/**
 * @typedef {object} Settings
 * @property {string} rulesDocument the document the check sends people to, from the repository's root
 * @property {import("./languages.mjs").CommentLanguage[]} languages the languages whose files are checked
 * @property {(language: string, type: string) => Length} findLength
 */

/** @type {Record<string, Length>} */
const DEFAULT_LENGTHS = {
  fileHeader: {passUpTo: 0, keepUpTo: null},
  classDoc: {passUpTo: 3, keepUpTo: 3},
  functionDoc: {passUpTo: 3, keepUpTo: 3},
  propertyDoc: {passUpTo: 0, keepUpTo: null},
  comment: {passUpTo: 0, keepUpTo: null},
};

const LENGTH_FIELDS = ["passUpTo", "keepUpTo"];

/** @param {string} message */
function fail(message) {
  throw new Error(`comments: ${SETTINGS_FILE}: ${message}`);
}

/** @param {unknown} value @returns {value is Record<string, unknown>} */
function isObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * @param {unknown} lengths a language's lengths, as the settings file gives them
 * @param {string} where the language, for messages
 */
function checkLengths(lengths, where) {
  if (!isObject(lengths)) {
    fail(`lengths.${where} isn't an object of comment types`);
  }
  for (const [type, length] of Object.entries(lengths)) {
    if (!COMMENT_TYPES.includes(type)) {
      fail(`lengths.${where}.${type} isn't a comment type: use one of ${COMMENT_TYPES.join(", ")}`);
    } else if (!isObject(length)) {
      fail(`lengths.${where}.${type} isn't an object with ${LENGTH_FIELDS.join(" and ")}`);
    }
    for (const [field, value] of Object.entries(length)) {
      const isCount = Number.isInteger(value) && value >= 0;
      if (!LENGTH_FIELDS.includes(field)) {
        fail(`lengths.${where}.${type}.${field} isn't one of ${LENGTH_FIELDS.join(", ")}`);
      } else if (!isCount && !(field === "keepUpTo" && value === null)) {
        fail(`lengths.${where}.${type}.${field} isn't a count of lines${field === "keepUpTo" ? " or null" : ""}`);
      }
    }
  }
}

/**
 * Reads the settings, the defaults where the file sets nothing
 * @param {string} repositoryRoot
 * @param {string} defaultRulesDocument the rules the check sends people to when the file names none
 * @returns {Settings}
 */
export function readSettings(repositoryRoot, defaultRulesDocument) {
  const settingsPath = path.join(repositoryRoot, SETTINGS_FILE);
  const settings = existsSync(settingsPath) ? JSON.parse(readFileSync(settingsPath, "utf8")) : {};
  return makeSettings(settings, defaultRulesDocument);
}

/**
 * @param {unknown} settings the settings file's contents
 * @param {string} defaultRulesDocument
 * @returns {Settings}
 */
export function makeSettings(settings, defaultRulesDocument) {
  if (!isObject(settings)) {
    fail("isn't an object");
  }
  const languageNames = LANGUAGES.map((language) => language.name);
  const {rulesDocument = defaultRulesDocument, languages = languageNames, lengths = {}, ...unknown} = settings;
  if (Object.keys(unknown).length > 0) {
    fail(`${Object.keys(unknown).join(", ")} isn't a setting: use rulesDocument, languages or lengths`);
  } else if (typeof rulesDocument !== "string") {
    fail("rulesDocument isn't a path");
  } else if (!Array.isArray(languages) || languages.some((name) => !languageNames.includes(name))) {
    fail(`languages isn't a list of languages from ${languageNames.join(", ")}`);
  } else if (!isObject(lengths)) {
    fail("lengths isn't an object of languages");
  }
  for (const [language, languageLengths] of Object.entries(lengths)) {
    if (language !== "default" && !languageNames.includes(language)) {
      fail(`lengths.${language} isn't a language: use default or one of ${languageNames.join(", ")}`);
    }
    checkLengths(languageLengths, language);
  }
  return {
    rulesDocument,
    languages: LANGUAGES.filter((language) => languages.includes(language.name)),
    findLength: (language, type) => ({
      ...DEFAULT_LENGTHS[type],
      ...lengths.default?.[type],
      ...lengths[language]?.[type],
    }),
  };
}
