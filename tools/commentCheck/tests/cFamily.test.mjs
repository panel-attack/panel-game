import assert from "node:assert/strict";
import { test } from "node:test";
import { findKeepProblem } from "../lib/judgeComments.mjs";
import { DEFAULT_SETTINGS, describe, describeUnjudged, finder, findInFile } from "./helpers.mjs";

/** @param {string} path @param {string[]} file @returns {Record<number, string?>} each comment's doc type by line */
function findDocTypes(path, file) {
  return Object.fromEntries(findInFile(path, file).map((comment) => [comment.line, comment.docType]));
}

test("C comments are found, but not slashes in strings or directives", () => {
  const comments = findInFile("src/garden.c", [
    "#include <stdio.h>", "// clang-format off", "static const char *path = \"a // b /* c */\";",
    "int count = 0; // plants in the bed", "int size = 0; // NOLINT", "/* a block", "   comment */", "int seeds;",
    "/* fall through */",
  ]);
  assert.equal(describe(comments), "src/garden.c:4 // plants in the bed, src/garden.c:6 /* a block /    comment */");
});

test("a C doc's type comes from the definition under it", () => {
  assert.deepEqual(findDocTypes("src/garden.h", [
    "#include <stddef.h>", "", "/** A bed of plants */", "struct bed {", "  /** How many plants fit */",
    "  size_t size;", "};", "/** The seasons */", "typedef enum {", "  /** When it grows */", "  SPRING,", "} season;",
    "/** Waters a bed */", "int water(struct bed *bed);", "/** The most beds */", "#define MOST_BEDS 4",
    "/** The larger count */", "#define LARGER(a, b) ((a) > (b) ? (a) : (b))", "/** Sows a bed */",
    "static inline void sow(struct bed *bed) {}", "/** A count of beds */", "typedef int count;",
    "/** The default bed */", "extern struct bed default_bed;",
  ]), {
    3: "classDoc", 5: "propertyDoc", 8: "classDoc", 10: "propertyDoc", 13: "functionDoc", 15: "propertyDoc",
    17: "functionDoc", 19: "functionDoc", 21: "classDoc", 23: "propertyDoc",
  });
});

test("a trailing ///< or /**< comment documents what it follows", () => {
  const comments = findInFile("src/garden.h", [
    "struct bed {", "  int size; ///< how many plants fit", "  int seeds; /**< the seeds left */",
    "  int water; // in liters", "};",
  ]);
  assert.deepEqual(comments.map((comment) => comment.docType), ["propertyDoc", "propertyDoc", null]);
});

test("macros the grammar can't read don't hide the definition under a doc", () => {
  assert.deepEqual(findDocTypes("src/garden.c", [
    "#include \"garden.h\"", "/* Waters a bed */", "GARDEN_API int water(struct bed *bed) {", "#ifdef SLOW_WATER",
    "  if (bed) {", "#else", "  if (bed && bed->size) {", "#endif", "    return 1;", "  }", "  return 0;", "}",
    "/* Sows a bed */", "static int sow(struct bed *bed) { return 0; }",
  ]), {2: "functionDoc", 13: "functionDoc"});
});

test("commented-out C code is marked, but prose and doc examples aren't", () => {
  const comments = findInFile("src/garden.c", [
    "void water(void) {", "  // free(buffer);", "  int a = 1;", "  /* #define SLOW_WATER 1 */", "  int b = 2;",
    "  // if the bed is dry; water it twice", "  int c = 3;", "  // count = beds[i].size;", "  int d = 4;",
    "  /* the beds; one per row */", "}", "/**", " * Adds two counts:", " *", " *     int sum = add(1, 2);", " */",
    "int add(int a, int b);",
  ]);
  assert.equal(describe(comments), "src/garden.c:2 // free(buffer); (code), "
    + "src/garden.c:4 /* #define SLOW_WATER 1 */ (code), src/garden.c:6 // if the bed is dry; water it twice, "
    + "src/garden.c:8 // count = beds[i].size; (code), src/garden.c:10 /* the beds; one per row */, "
    + "src/garden.c:12 /** /  * Adds two counts: /  * /  *     int sum = add(1, 2); /  */");
});

test("prose the grammar can read as an expression isn't code when it names a keyword", () => {
  const comments = findInFile("src/garden.c", [
    "enum kind {", "  SEED,  /* load-time <const> value;", "           slot = first index in 'beds.list' */", "};",
  ]);
  assert.equal(describe(comments), "src/garden.c:2 /* load-time <const> value; /            slot = first index in "
    + "'beds.list' */");
});

test("a C file header may sit under an SPDX line, and its marker lines aren't counted", () => {
  const comments = findInFile("src/garden.c", [
    "// SPDX-License-Identifier: MIT", "/*", " * Grows the garden", " */", "#include \"garden.h\"", "/*", " * One",
    " * two", " * three", " * four", " */", "int water(void);",
  ]);
  assert.equal(comments[0].textLineCount, 1);
  assert.equal(findKeepProblem(comments[0], "fileHeader", "names the library", DEFAULT_SETTINGS), null);
  assert.equal(comments[1].docType, "functionDoc");
  assert.equal(describeUnjudged(comments), "src/garden.c:2 /* /  * Grows the garden /  */, "
    + "src/garden.c:6 /* /  * One /  * two /  * three /  * four /  */");
});

test("Objective-C headers are told from C headers by what they declare", () => {
  const languages = DEFAULT_SETTINGS.languages;
  assert.equal(finder.findLanguage("Garden.h", "@interface Garden : NSObject\n@end\n")?.name, "objc");
  assert.equal(finder.findLanguage("garden.h", "int water(void);\n")?.name, "c");
  assert.equal(finder.findLanguage("Garden.m", "")?.name, "objc");
  assert.ok(languages.some((language) => language.name === "c"));
});

test("an Objective-C doc's type comes from the declaration under it", () => {
  assert.deepEqual(findDocTypes("Garden.h", [
    "#import <Foundation/Foundation.h>", "", "NS_ASSUME_NONNULL_BEGIN", "", "/// The seasons",
    "typedef NS_ENUM(NSInteger, GardenSeason) {", "  /// When it grows", "  GardenSeasonSpring,", "};", "",
    "/// What a plant needs", "@protocol GardenNeeds <NSObject>", "/// Feeds it", "- (void)feed;", "@end", "",
    "/// A garden of beds", "API_AVAILABLE(macos(10.15), ios(13.0))", "@interface Garden : NSObject",
    "/// How many beds fit", "@property (nonatomic, readonly) NSInteger size;", "/// Waters every bed",
    "- (void)waterWithAmount:(NSInteger)amount NS_SWIFT_NAME(water(amount:));", "/// Makes a garden",
    "+ (instancetype)gardenWithSize:(NSInteger)size;", "@end", "", "NS_ASSUME_NONNULL_END",
  ]), {
    5: "classDoc", 7: "propertyDoc", 11: "classDoc", 13: "functionDoc", 17: "classDoc", 20: "propertyDoc",
    22: "functionDoc", 24: "functionDoc",
  });
});

test("commented-out Objective-C code is marked", () => {
  const comments = findInFile("Garden.m", [
    "#import \"Garden.h\"", "@implementation Garden", "- (void)feed {", "  // [self waterWithAmount:2];",
    "  int a = 1;", "  // NSLog(@\"fed %d\", a);", "  int b = 2;", "  // feed each bed in turn", "}", "@end",
  ]);
  assert.equal(describe(comments), "Garden.m:4 // [self waterWithAmount:2]; (code), "
    + "Garden.m:6 // NSLog(@\"fed %d\", a); (code), Garden.m:8 // feed each bed in turn");
});
