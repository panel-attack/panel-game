// Installs and builds the native tree-sitter runtime and the grammars a repository checks, once per clone, and loads them.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const PACKAGE_DIRECTORY = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const INSTALL_FILES = ["package.json", "package-lock.json", ".npmrc"];
const RUNTIME_PACKAGE = "tree-sitter";
const LOCK_ABANDONED_MILLISECONDS = 10 * 60 * 1000;

/** @returns {string} where the packages are installed: shared by every worktree of the clone, outside its files */
function findInstallDirectory() {
  const gitDirectory = execFileSync("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"],
    {cwd: PACKAGE_DIRECTORY, encoding: "utf8"}).trim();
  return path.join(gitDirectory, "commentCheck");
}

/**
 * @typedef {object} Install what an install directory holds, as its stamp file records it
 * @property {string} packages the hash of the package-lock.json installed and the major version of node it was built for
 * @property {string[]} grammarPackages the grammars built
 */

/** @returns {string} the hash of package-lock.json and the major version of node, which an install must match */
function describeWantedPackages() {
  const lock = readFileSync(path.join(PACKAGE_DIRECTORY, "package-lock.json"));
  return `node ${process.versions.node.split(".")[0]}, lock ${createHash("sha256").update(lock).digest("hex")}`;
}

/** @param {string} stampPath @returns {Install?} */
function readInstall(stampPath) {
  try {
    return JSON.parse(readFileSync(stampPath, "utf8"));
  } catch {
    return null;
  }
}

/**
 * Installs the runtime and grammars unless the install directory already holds the ones package-lock.json names,
 * built for this major version of node. Grammars another repository setting built stay built, so checks wanting
 * different languages share one install
 * @param {string[]} grammarPackages the npm packages of the grammars to build
 * @returns {string} the install directory
 */
export function installDependencies(grammarPackages) {
  const installDirectory = findInstallDirectory();
  const stampPath = path.join(installDirectory, "installed");
  const packages = describeWantedPackages();
  const findMissing = () => {
    const installed = readInstall(stampPath);
    return installed?.packages === packages ? grammarPackages.filter((name) => !installed.grammarPackages.includes(name))
      : null;
  };
  if (findMissing()?.length === 0) {
    return installDirectory;
  }
  mkdirSync(installDirectory, {recursive: true});
  const releaseLock = lockInstallDirectory(installDirectory);
  try {
    const missing = findMissing();
    if (missing === null) {
      install(installDirectory, grammarPackages);
      writeFileSync(stampPath, JSON.stringify({packages, grammarPackages}));
    } else if (missing.length > 0) {
      build(installDirectory, missing);
      const built = [...readInstall(stampPath).grammarPackages, ...missing];
      writeFileSync(stampPath, JSON.stringify({packages, grammarPackages: built}));
    }
  } finally {
    releaseLock();
  }
  return installDirectory;
}

/**
 * Waits until no other check is installing, as two npm runs in one directory break each other's install
 * @param {string} installDirectory
 * @returns {() => void} releases the lock
 */
function lockInstallDirectory(installDirectory) {
  const lockPath = path.join(installDirectory, "installing");
  const startTime = Date.now();
  for (;;) {
    try {
      mkdirSync(lockPath);
      return () => rmSync(lockPath, {recursive: true, force: true});
    } catch (error) {
      if (error.code !== "EEXIST") {
        throw error;
      } else if (Date.now() - statSync(lockPath).mtimeMs > LOCK_ABANDONED_MILLISECONDS) {
        rmSync(lockPath, {recursive: true, force: true});
      } else if (Date.now() - startTime > LOCK_ABANDONED_MILLISECONDS) {
        throw new Error(`another check has been installing tree-sitter for too long: remove ${lockPath} if none is`);
      }
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 200);
    }
  }
}

/** @param {string} installDirectory @param {string[]} npmArguments runs npm, writing its output to standard error */
function runNpm(installDirectory, npmArguments) {
  const npm = process.platform === "win32" ? "npm.cmd" : "npm";
  execFileSync(npm, [...npmArguments, "--prefix", installDirectory], {cwd: installDirectory,
    stdio: ["ignore", process.stderr, process.stderr], shell: process.platform === "win32"});
}

/**
 * Installs the packages package-lock.json names and builds the runtime and grammars
 * @param {string} installDirectory
 * @param {string[]} grammarPackages
 */
function install(installDirectory, grammarPackages) {
  process.stderr.write(`comments: installing tree-sitter in ${installDirectory}, once per clone\n`);
  for (const file of INSTALL_FILES) {
    copyFileSync(path.join(PACKAGE_DIRECTORY, file), path.join(installDirectory, file));
  }
  runNpm(installDirectory, ["ci"]);
  build(installDirectory, [RUNTIME_PACKAGE, ...grammarPackages]);
}

/**
 * Builds native packages already installed
 * @param {string} installDirectory
 * @param {string[]} nativePackages
 */
function build(installDirectory, nativePackages) {
  for (const nativePackage of nativePackages) {
    const buildFile = path.join(PACKAGE_DIRECTORY, "grammars", `${nativePackage}.gyp`);
    if (existsSync(buildFile)) {
      copyFileSync(buildFile, path.join(installDirectory, "node_modules", nativePackage, "binding.gyp"));
    }
  }
  // npm ci runs no install scripts, as tree-sitter-swift's would download a tree-sitter CLI the check never runs, so
  // the native packages are rebuilt by name: each takes its prebuilt binary when it loads on this node, and compiles
  // otherwise
  runNpm(installDirectory, ["rebuild", "--ignore-scripts=false", ...nativePackages]);
}

/**
 * Installs the runtime and grammars if needed and loads them
 * @param {string[]} grammarPackages the npm packages of the grammars to load
 * @returns {Promise<{Parser: any, grammars: Map<string, any>}>} the parser class, and each grammar by its package
 */
export async function loadTreeSitter(grammarPackages) {
  const installDirectory = installDependencies(grammarPackages);
  const require = createRequire(path.join(installDirectory, "package.json"));
  // import rather than require, as the Lua grammar's binding is an ES module that awaits at its top level
  const load = async (name) => (await import(pathToFileURL(require.resolve(name)).href)).default;
  const Parser = await load(RUNTIME_PACKAGE);
  const grammars = new Map();
  for (const name of grammarPackages) {
    grammars.set(name, await load(name));
  }
  return {Parser, grammars};
}
