-- Finds the functions a diff adds whose names break the naming rules in CONTRIBUTING.md: a name starts with a verb or a question
-- word, so a reader tells from a call alone whether it acts or answers, has no _ in it, and says what it acts on if it
-- takes parameters. Only new names are checked; a function the diff edits or moves keeps its name.
local DiffLines = require("DiffLines")

local FunctionNameLint = {}

-- Words a name may start with that say it answers rather than acts; CONTRIBUTING.md says what each promises
local QUESTION_WORDS = {
  "get", "find", "count", "list", "is", "has", "can", "should", "was", "were", "are", "does", "did", "will", "needs",
  "contains", "exists", "supports", "to", "from",
}

-- Words a name may start with that say when it runs or what it makes
local KIND_WORDS = {"on", "new", "custom", "test"}

-- Verbs a name may start with. A verb missing here is added in the commit that first uses it; a word that is mostly a noun
-- (title, score, color, icon, size of a thing) stays out, since a name starting with it reads as the thing, not the act.
local VERBS = {
  "abort", "accept", "access", "accumulate", "acknowledge", "acquire", "activate", "adapt", "add", "adjust", "advance",
  "aim", "align",
  "allocate", "allow", "alter", "analyze", "animate", "announce", "annotate", "append", "apply", "approve", "archive",
  "arrange", "ask", "assemble", "assert", "assign", "attach", "attempt", "authenticate", "authorize", "await", "award",
  "back", "bake", "ban", "begin", "bind", "blend", "block", "blink", "boot", "bounce", "break", "bring", "broadcast", "browse",
  "build", "bump", "bundle", "cache", "calculate", "call", "cancel", "capture", "carry", "cast", "catch", "center",
  "change", "charge", "check", "choose", "claim", "clamp", "clean", "cleanup", "clear", "click", "clip", "clone",
  "close", "collapse", "collect", "combine", "commit", "compare", "compile", "complete", "compose", "compress",
  "compute", "concat", "configure", "confirm", "connect", "consume", "continue", "convert", "copy", "correct", "crash",
  "create", "crop", "cut", "deactivate", "debounce", "decide", "declare", "decode", "decompress", "decrement",
  "deduplicate", "defer", "define", "deinit", "deinitialize", "delay", "delete", "deliver", "deny", "deregister",
  "derive", "describe", "deserialize", "destroy", "detach", "detect", "determine", "dim", "disable", "discard",
  "disconnect", "discover", "dismiss", "dispatch", "dispose", "distribute", "divide", "do", "download", "drag", "draw",
  "drain", "drop", "dump", "duplicate", "ease", "edit", "eject", "emit", "empty", "enable", "encode", "end", "enforce",
  "enqueue", "ensure", "enter", "enumerate", "erase", "escape", "estimate", "evaluate", "evict", "exchange", "exclude",
  "execute", "exit", "expand", "expect", "expire", "explain", "export", "expose", "extend", "extract", "fade", "fail",
  "fall", "fetch", "feed", "fill", "filter", "finalize", "finish", "fire", "fit", "fix", "flash", "flatten", "flip",
  "flush", "focus", "fold", "follow", "force", "forget", "format", "forward", "freeze", "gather", "generate", "give",
  "go", "grab", "grant", "grow", "guard", "guess", "halt", "handle", "hash", "hide", "highlight", "hit", "hold", "hook",
  "ignore", "import", "include", "increase", "increment", "infer", "init", "initialize", "inject", "insert", "inspect",
  "install", "interpolate", "invalidate", "invert", "invoke", "iterate", "join", "jump", "keep", "kick", "kill", "land",
  "launch", "lay", "leave", "lerp", "let", "limit", "load", "localize", "lock", "log", "login", "logout", "look",
  "loop", "lower", "make", "manage", "map", "mark", "measure", "merge", "migrate", "mirror", "mix", "modify", "mount",
  "move", "multiply", "mute", "navigate", "normalize", "notify", "observe", "obtain", "occupy", "offer", "open",
  "order", "override", "overwrite", "pack", "pad", "paint", "parse", "pass", "paste", "patch", "pause", "peek",
  "perform", "persist", "pick", "pin", "place", "play", "poll", "pop", "populate", "precompute", "prefer", "prefetch",
  "preload", "prepare", "prepend", "preserve", "press", "prettify", "prevent", "print", "printf", "process", "produce",
  "promote", "prompt", "propagate", "protect", "provide", "prune", "publish", "pull", "pump", "push", "put", "quantize",
  "queue", "quit", "raise", "randomize", "reach", "react", "read", "readback", "rearrange", "reassign", "rebuild",
  "recalculate", "receive", "reconnect", "record", "recover", "redirect", "redraw", "reduce", "refresh", "refuse",
  "regenerate", "register", "reject", "release", "reload", "remember", "remove", "rename", "render", "reorder",
  "repair", "repeat", "replace", "report", "request", "require", "reserve", "reset", "resign", "resize", "resolve",
  "respond", "restart", "restore", "restrict", "resume", "retry", "return", "reveal", "reverse", "revert", "rewind",
  "rewrite", "roll", "rollback", "rotate", "route", "run", "sanitize", "save", "scale", "scan", "schedule", "scroll",
  "search", "seed", "seek", "select", "send", "separate", "serialize", "serve", "set", "settle", "setup", "shake", "share",
  "shift", "show", "shrink", "shuffle", "shutdown", "sign", "simulate", "skip", "sleep", "slice", "slide", "snap",
  "solve", "sort", "spawn", "spectate", "split", "squash", "start", "step", "stop", "store", "stretch", "strip",
  "submit", "subscribe", "substitute", "subtract", "suggest", "sum", "summarize", "supply", "suppress", "swap",
  "switch", "sync", "synchronize", "take", "taunt", "tell", "terminate", "throttle", "tick", "toggle", "trace", "track",
  "train", "transfer", "transform", "translate", "trap", "traverse", "trigger", "trim", "truncate", "try", "turn",
  "tween", "undo", "unfold", "uninstall", "unload", "unlock", "unmount", "unmute", "unpack", "unpause", "unregister",
  "unrestrict", "unsubscribe", "update", "upgrade", "upload", "use", "validate", "verify", "visit", "void", "wait", "wake",
  "walk", "warn", "watch", "withdraw", "wrap", "write", "yield",
}

-- Names LÖVE calls by, all lowercase, which a table forwarding them keeps
local LOVE_CALLBACKS = {
  "draw", "update", "load", "keypressed", "keyreleased", "textinput", "textedited", "mousepressed", "mousereleased",
  "mousemoved", "wheelmoved", "joystickpressed", "joystickreleased", "joystickaxis", "joystickhat", "joystickadded",
  "joystickremoved", "gamepadpressed", "gamepadreleased", "gamepadaxis", "touchpressed", "touchreleased", "touchmoved",
  "resize", "focus", "mousefocus", "visible", "quit", "filedropped", "directorydropped", "lowmemory", "displayrotated",
  "threaderror", "errorhandler", "errhand", "run",
}

-- One-word names that say enough although they take parameters, as every class that has them means the same by them
local WELL_KNOWN_WORDS = {
  "activate", "clone", "contains", "create", "draw", "load", "pop", "push", "render", "update", "validate",
}

-- Tests, which name their helpers as they read best
local TEST_PATHS = {"^client/tests/", "^common/tests/", "^server/tests/"}

local isStartingWord = {}
for _, list in ipairs({QUESTION_WORDS, KIND_WORDS, VERBS}) do
  for _, word in ipairs(list) do
    isStartingWord[word] = true
  end
end
local isLoveCallback = {}
for _, name in ipairs(LOVE_CALLBACKS) do
  isLoveCallback[name] = true
end
local isWellKnownWord = {}
for _, word in ipairs(WELL_KNOWN_WORDS) do
  isWellKnownWord[word] = true
end

---@class FunctionNameProblem : LintProblem
---@field name string the function's own name, without the table it is on

---@param path string
---@return boolean
local function isSkipped(path)
  if not path:find("%.lua$") then
    return true
  end
  for _, pattern in ipairs(TEST_PATHS) do
    if path:find(pattern) then
      return true
    end
  end
  return false
end

-- The name a line of code defines a function by, without the table it is on, if it defines one
---@param code string
---@return string? name
---@return boolean takesParameters other than self; a list that goes on on the next line counts as some
local function findDefinedFunction(code)
  local fullName, parameters = code:match("^%s*local%s+function%s+([%w_]+)%s*%((.*)")
  if not fullName then
    fullName, parameters = code:match("^%s*function%s+([%w_.:]+)%s*%((.*)")
  end
  if not fullName then
    return nil, false
  end
  local parametersAfterSelf = parameters:gsub("^%s*self%s*,?", "")
  return fullName:match("([%w_]+)$"), not parametersAfterSelf:find("^%s*%)")
end

-- The first word of a camelCase name, lowercased
---@param name string
---@return string
local function getFirstWord(name)
  local bare = name:gsub("^_+", "")
  return (bare:match("^[a-z]+") or bare:match("^[A-Z][a-z]*") or bare):lower()
end

-- What is wrong with the name, nil when nothing is
---@param name string
---@param takesParameters boolean
---@return string?
local function findProblemWith(name, takesParameters)
  if name:find("^__") or isLoveCallback[name] then
    return nil
  elseif name:find("_") then
    return "has _ in it; name it in camelCase"
  elseif not isStartingWord[getFirstWord(name)] then
    return "doesn't start with a verb: start a query with get, find, is, has, can or should, an action with the verb for "
      .. "what it does. If \"" .. getFirstWord(name) .. "\" is a verb, add it to VERBS in tools/lint/FunctionNameLint.lua"
  elseif takesParameters and not name:find("%u") and not isWellKnownWord[name] then
    return "doesn't say what it acts on, which only its parameters do; add that to the name, such as landOnTarget for land"
  end
end

---@class FunctionDefinition
---@field path string
---@field line integer
---@field name string
---@field takesParameters boolean

-- Reads the functions the diff defines on its added lines and the names it defines on its removed ones
---@param diff string the output of git diff -U0
---@return FunctionDefinition[] added
---@return table<string, boolean> isRemovedName
local function readDefinitions(diff)
  local added = {}
  local isRemovedName = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local name, takesParameters = findDefinedFunction(diffLine.text)
    if name and not diffLine.isAdded then
      isRemovedName[name] = true
    elseif name and diffLine.path then
      added[#added + 1] = {path = diffLine.path, line = diffLine.line, name = name, takesParameters = takesParameters}
    end
  end
  return added, isRemovedName
end

-- Returns the functions the diff adds that break a naming rule, in the diff's order. A name the diff also removes is an
-- edited or moved function, and is left alone, as are tests and libraries written elsewhere.
---@param diff string the output of git diff -U0
---@return FunctionNameProblem[]
function FunctionNameLint.findProblems(diff)
  local added, isRemovedName = readDefinitions(diff)
  local problems = {}
  for _, definition in ipairs(added) do
    if not isRemovedName[definition.name] and not isSkipped(definition.path) then
      local message = findProblemWith(definition.name, definition.takesParameters)
      if message then
        problems[#problems + 1] = {path = definition.path, line = definition.line, name = definition.name,
          message = definition.name .. " " .. message}
      end
    end
  end
  return problems
end

return FunctionNameLint
