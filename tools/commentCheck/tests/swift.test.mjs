import assert from "node:assert/strict";
import { test } from "node:test";
import { findKeepProblem } from "../lib/judgeComments.mjs";
import { DEFAULT_SETTINGS, describe, describeUnjudged, findInFile } from "./helpers.mjs";

/** @param {string[]} file @returns {Record<number, string?>} each comment's doc type by line */
function findDocTypes(file) {
  return Object.fromEntries(findInFile("Sources/Garden.swift", file).map((comment) => [comment.line, comment.docType]));
}

test("Swift comments are found, but not slashes in strings or directives", () => {
  const comments = findInFile("Sources/Garden.swift", [
    "// swift-tools-version:5.9", "import Foundation", "// swiftlint:disable line_length", "// MARK: - Watering",
    "let path = \"http://example.com/a // b\"", "let note = \"\"\"", "    // not a comment", "    \"\"\"",
    "let count = 1 // plants in the bed", "/* a block", "   comment */", "let size = 2",
  ]);
  assert.equal(describe(comments), "Sources/Garden.swift:9 // plants in the bed, "
    + "Sources/Garden.swift:10 /* a block /    comment */");
});

test("a Swift doc's type comes from the declaration under it", () => {
  assert.deepEqual(findDocTypes([
    "import Foundation", "", "/// A bed of plants", "public struct Bed {", "  /// How many plants fit", "  var size = 0",
    "  /// Makes an empty bed", "  public init() {}", "  /// Waters every plant", "  @discardableResult",
    "  @MainActor func water() -> Int { 0 }", "  /// The plant at an index", "  subscript(index: Int) -> Int { 0 }",
    "}", "/// What a plant needs", "protocol Needs {", "  /// The water it needs", "  var water: Int { get }",
    "  /// Feeds it", "  func feed()", "}", "/// The seasons", "enum Season {", "  /// When it grows", "  case spring",
    "}", "/// A name for a count", "typealias Count = Int", "/// A garden of beds", "final class Garden {}",
    "/// Adds beds", "extension Garden {}", "// the default bed", "let bed = Bed()",
  ]), {
    3: "classDoc", 5: "propertyDoc", 7: "functionDoc", 9: "functionDoc", 12: "functionDoc", 15: "classDoc",
    17: "propertyDoc", 19: "functionDoc", 22: "classDoc", 24: "propertyDoc", 27: "classDoc", 29: "classDoc",
    31: "classDoc", 33: "propertyDoc",
  });
});

test("commented-out Swift code is marked, but prose and doc examples aren't", () => {
  const comments = findInFile("Sources/Garden.swift", [
    "import Foundation", "func water() {", "  // let count = beds.count", "  let a = 1", "  // guard let bed else { return }",
    "  let b = 2", "  // if the bed is dry, water it twice", "  let c = 3", "  // bed.water(twice: true)", "  let d = 4",
    "  // return the count of beds", "}", "/// Adds two counts:", "///", "///     let sum = add(1, 2)",
    "func add(_ a: Int, _ b: Int) -> Int { a + b }",
  ]);
  assert.equal(describe(comments), "Sources/Garden.swift:3 // let count = beds.count (code), "
    + "Sources/Garden.swift:5 // guard let bed else { return } (code), "
    + "Sources/Garden.swift:7 // if the bed is dry, water it twice, Sources/Garden.swift:9 // bed.water(twice: true) (code), "
    + "Sources/Garden.swift:11 // return the count of beds, Sources/Garden.swift:13 /// Adds two counts: / /// / "
    + "///     let sum = add(1, 2)");
});

test("a Swift file header starts under the tools version", () => {
  const comments = findInFile("Package.swift", [
    "// swift-tools-version:5.9", "// Builds the garden library", "import PackageDescription", "// the products",
    "let products = 1",
  ]);
  assert.equal(findKeepProblem(comments[0], "fileHeader", "names what it builds", DEFAULT_SETTINGS), null);
  assert.ok(findKeepProblem(comments[1], "fileHeader", "names what it builds", DEFAULT_SETTINGS));
});

test("short Swift docs pass, and the rest wait to be judged", () => {
  const comments = findInFile("Sources/Garden.swift", [
    "import Foundation", "/// Waters a bed", "func water() {}", "/// The count of beds", "var count = 0",
    "/// One", "/// two", "/// three", "/// four", "func sow() {}",
  ]);
  assert.equal(describeUnjudged(comments), "Sources/Garden.swift:4 /// The count of beds, "
    + "Sources/Garden.swift:6 /// One / /// two / /// three / /// four");
});
