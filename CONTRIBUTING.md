# Contributing Code

The best place to coordinate contributions is through the issue tracker and the [official Discord server](http://discord.panelattack.com).

If you have an idea, please reach out in the #pa-development channel of the discord or on github to make sure others agree and coordinate.  

Whether you write changes or review them, run `sh tools/setup.sh` once in your clone: commit messages then start from `.gitmessage`, and git refuses a commit that breaks the rules `tools/lint` checks, drops a section of the message, or adds a comment nobody judged.

Please follow the following code guidelines when contributing:

- Keep the code maintainable and clean
- Annotate new classes and table structures for use with the [Lua Language Server](https://luals.github.io/wiki/annotations/)
- Make sure the testLauncher successfully completes all tests
  - if sensible for your contribution, please consider adding a unit or integration test  
  depending on the topic we may not accept a PR without
- Always add new localization entries at the bottom of localization.csv; localization fixes by users are difficult to apply if new entries appear in the middle
- Follow the formatting guidelines below

Additionally we ask that you avoid use of LuaJIT's ffi module. LuaJIT is disabled on Android, our weakest platform, making ffi extremely slow there.

Finally, some more guidelines apply for code that runs in the gameplay loop:

- Keep it deterministic  
The engine runs frame by frame for rollback netcode, so gameplay code must give the same result on every machine and when replayed
- Be mindful of performance  
In particular avoid the use of shortlived tables to not overwhelm the garbage collector
- Gameplay graphics have to be able to derive their state from the game state at any time and cannot rely on being updated  
This is to ensure that graphics remain functional and consistent with rollback and rewind

## Design guidelines

### One way of doing things

Before adding a helper, constant, field, callback or mechanism, find the one the code already has for that job and use or extend it. A second way of doing something beside an existing one is a bug, and so is a change that adds two ways at once, such as two press handlers, two ways of defining layout rules or two ways of scrolling. If the existing way is wrong, fix it rather than adding another.

### Failures are loud

- A state our own code should never reach is a bug: let it error, with `assert` or `error` saying what was wrong. Don't add a fallback value, a default branch, an option or a special case that carries on.
- Use `pcall` only where a failure comes from outside our code and is then reported: a mod's or theme's files, the user's files, the network. Never wrap our own code in `pcall` to keep going.
- A mod or theme may leave out what the default one provides, and the default's is used. Anything it does give that is wrong, such as a file it names that is missing, an unknown key or a bad value, is shown to the user the way a broken mod is, never silently replaced.

### Small decoupled classes, no global state

- Each class has one main purpose; prefer several small classes over one large one. Functions are small, do one thing and don't nest deeply.
- A class gets what it needs from whoever owns it (constructor arguments, its scene, its parent element), not from a global. Don't add reads of `GAME` or other globals, or module-level state that tracks instances so a global function can act on them all; the owner of each instance calls it instead, as the owner of a UI tree lays it out.
- UI elements change state, lay out and draw at set times, given in the class docs of `client/src/ui/UIElement.lua`.

### Classes, requires and logging

- Anything with instances is a `class(init, parent)`: the constructor is the first argument and the parent class, if any, the second. Don't hand-make a metatable with a `.new` function; a named alternative constructor such as `InputBudget.standard()` calls the class. Plain module tables are for stateless helpers.
- Every `require` goes at the top of the file, assigned to a local; never inside a function, mid-file or inline.
- Log with `logger` from `common.lib.logger`, never `print`.
- Code that breaks these rules exists; fix it in code you are changing rather than copying it.

### Naming

- A name tells the reader what a value holds or what a function does without reading its body; a function's name is the action and what it acts on.
- A name says it all without the parameters, which a reader sees only where the function is defined: `landOnTarget(source, target)`, not `land(source, target)`. A name of one word that takes parameters is only for what every class means the same by, such as `update` and `draw`.
- A field's name says what is in it, not only what state that is in: `telegraphedAttacks`, not `telegraphed`.
- A function's name starts with a verb or a question word, never a noun or an adjective (`title`, `sizing`, `pressed`), so a call alone tells whether it answers or acts. The first word promises:
  - `get`, `find`, `count`, `list`: returns a value and changes nothing a caller can see; filling a cache doesn't count
  - `is`, `has`, `can`, `should`, `does`: returns a boolean
  - `set`: stores the value given; `show`, `hide`: changes what is visible now; `start`: begins something that ends later, such as a transition
  - `on`: runs when the named event happens; `to`: returns the value converted; `create`, `new`: returns a new object
  - any other verb: does what the verb says to what the rest of the name says
- The verb names everything a caller sees happen, not one step of it: a function that saves a config isn't `nameFolderFontInConfig`, and one that starts a transition isn't `showTopScene`.
- Every function, other than helpers of a test, has a comment that says what it does, with a `---@param` for each argument and a `---@return` for each value. It says what each argument does and how the arguments affect each other, such as which one is ignored when another is given and when a callback runs.
- Function names are camelCase with no `_`, except Lua's metamethods such as `__index`.
- `sh tools/setup.sh` makes git check the names of the functions each commit adds, and refuse the commit when one breaks these rules; pull requests get a warning for each.
- A boolean, and a function returning one, reads as a yes/no question: `isPressed`, `isOnScreen`, `shouldDispatchInputs`.
- Name things by what they mean, not by how they were computed or where they came from. Put units and coordinate spaces in the name when they matter: `secondsHeld`.
- Use the words the project, or the API it follows, already uses, such as Clay's terms in layout and "touch" for touch and mouse input; never invent a synonym.
- Use American spelling: center, color, behavior.

### Documentation

- Document each fact once, in the file that owns it, usually its class docs; other docs point there. `docs/Understanding the Codebase.md` only points to where each part is documented.
- How the code works is documented in the code, by its names and by the docs of the class or function that does it, never in a separate file.
- Document the contract and the intent: what a class is for, what a function does and what its callers must know. Leave out defaults a reader would assume, implementation details that may change, and how the code happens to be used today.
- The docs for modders in `docs/` describe only what is released and supported; leave out features and formats that aren't ready for mods to rely on.

### Comments

A comment says what no name, test or commit message can, and stays true after the commit that adds it. Four kinds are worth writing:

- A file header: what the file is for, and how to run it when no runner finds it.
- A class doc: a short overview of what the class is for, in three lines or fewer, above its `---@class` line.
- A function doc: what the function does and what its callers must know, such as side effects, the order calls must come in and what it returns at the edges, in three lines or fewer. A test's doc says the behavior the test holds.
- Why code that looks wrong is right because of something outside the game: LÖVE, a library, a platform or the server's protocol.

Anything else goes:

- What a value holds, or why the game's own code looks odd, goes in a name: rename the field, local or function, or split the code until it reads.
- Why the change was made, or what the code did before, goes in the commit message. A behavior a test checks needs no comment.
- A workaround for a bug: fix the bug, or file an issue.
- Code left off for a developer to switch on: delete it, or make it a debug setting.
- The next line or an annotation again in prose, labels such as `Note:`, line numbers and other details the next refactor breaks, commented-out code, and anything wrong or incomplete.

`-- after the mode's own elements, so the pause menu draws over them` above `self:createPauseMenu()` says why the line moved, which matters only until it is committed, and a test checks the order; it goes.

After `sh tools/setup.sh`, git lists each comment a commit adds, other than short class and function docs. Delete each one, or keep it with the command git prints and the reason it is necessary.

## Pull requests

Pull requests target `main`, unless they are built on another branch or are a spot fix for a release.

Follow the directions in the PR template and fill it out.

### Reviewing PRs

- **Be clear on feedback** Indicate if each change is **Required** (this has to change before merge), a **Suggestion** (take it or leave it), or **Follow-up** (worth fixing, fine in a later PR).
- **Suggest the fix.** Give the author actionable steps on what they should do instead.

## Branches and releases

- `main` is where development happens.
- `beta` holds what beta releases are built from. A beta release starts by merging `main` into `beta`.
- `stable` holds what stable releases are built from. A stable release starts by merging `beta` into `stable`.

A spot fix is one a release needs before the next of these merges. Cut its branch from the release branch that needs it, `beta` or `stable`, and target that branch. Fixes that go into `stable` are then merged into `beta`, and whatever goes into `beta` is merged into `main`, so no branch misses one.

## Monthly status update

Once a month the maintainer calls for a status update in the development channel of the
[Discord server](http://discord.panelattack.com). Anyone active that month posts their rough
availability and what they intend to work on, so it's clear who is on what and roughly when.
"Nothing this month" is a perfectly good answer.

## Annotation guidelines

If you just go by what you see you will probably not go wrong but a bit of a breakdown why and how we use annotations.

Using a generic `table` as a type for data structures makes it difficult to know what data is expected, so type every field.

You should only mark a type as being possibly nil if the uses of it can function without it. If the class or API needs it to function, don't allow it to be nil.

- **Nil is normal**, such as a label without a fill: mark the type with `?`. When using it, copy the value to a local and check the local with `if`.

```Lua
local fill = self.fillColors
if fill then
  drawFill(fill)
end
```

- **Nil would be a bug**: leave the `?` off and fix the source, so the value is always set there. Set a field in the constructor, and have the caller pass a value it already has or has checked rather than let the function look it up again. Don't check at each place that reads it. An `assert` is for the rare state the source can't rule out, see [Failures are loud](#failures-are-loud).
- **In a test**, a part that is optional in the game but that the test set up can't be missing: assert it once, where you copy it to a local, as in `local label = assert(choice.label)`.
- **Don't hide a nil** with `@cast`, `@as`, `@diagnostic disable` or a fallback such as `or {}`.

### Casting to a class

Don't check what class a value is, or cast it to one with `@cast` or `@as`, to reach what only that class has. The navigation stack holds any scene, so what it returns is a `Scene`; code that needs more than a `Scene` has lost the type somewhere earlier. A cast only quiets LuaLS: nothing checks it when the game runs, it stays quiet when the value turns out to be another class, and every new class needs another branch wherever the class is checked.

```Lua
-- wrong: Game has to know every scene that treats a dropped replay differently
if getmetatable(scene) == ReplayBrowserScene then
  ---@cast scene ReplayBrowserScene
  scene:openDroppedReplay(replay)
else
  navigationStack:push(ReplayBrowserScene({replay = replay}))
end

-- right: Scene declares openDroppedReplay, and each scene that takes a drop decides what it does
scene:openDroppedReplay(replay)
```

Fix where the type was lost instead:

- **The code made the object**: keep it in a local or pass it along, rather than getting it back from a list that holds any class.
- **The code acts on whatever object is there**: declare the method on the class it has, and let each subclass decide what it does.
- **A function or field is declared too broadly**: declare the type it really holds.
- **A test wants a subclass's field**: it is usually checking how something is stored. Check what a player or caller sees, such as the title shown, or test the class on its own with an object the test makes.

Data from outside our code, such as decoded JSON, has no type of its own: declare it once with `---@type` on the local that receives it, where it is checked. `sh tools/setup.sh` makes git refuse a commit that adds a cast to a class, and a pull request that adds one fails.

### Annotation reference

- Use @class to define metatables for object construction made with `class`
- Use @class to define non-trivial non-class data structures used between different classes
- Declare every field a class has with @field and try to describe it
  - love types are available as `love.LoveType`, e.g. `love.Quad` when the object would yield `Quad` as the result of `object:type()`.
- The inheritance feature of the @class annotation does not need to reflect the real inheritance
  - in particular you may want to "inherit" from Signal or other behaviour mix-ins so its functions do not get flagged as unknown
- Annotate function parameters with @param and possible return values with @return 
- Use `\n` and a new line starting with `---` to linebreak comments for annotations
- Use @module to "require" a file if a class definition is not recognized

`.luarc.json` holds the LuaLS settings that help with annotations and filtering out some files and "problems" LuaLS would flag otherwise. `.vscode/launch.json.template` holds suggested launch configurations.

## Formatting Guidelines

- Use `""` for strings and `''` to escape quotation marks
- Constants should be `ALL_CAPS_WITH_UNDERSCORES_BETWEEN_WORDS`
- Class names are nouns starting with a capital, with acronyms in capitals, like `BattleRoom` or `UIKeyPress`
- All other names use `camelCase`
- Class functions taking `self` as an argument should use `:` notation
- You should set your editor to use 2 spaces of identation. (not tabs)
- Avoid lines longer than 140 characters
- All control flow like `if` and functions should be on multiple lines, not condensed into a single line. Putting it all on a single line can make it harder to follow the flow.
- An assignment or a `return` uses at most one `and` or `or`, and a condition uses only `and`s or only `or`s. A `return` that checks a longer list of things joins them with `and` alone, each on its own line. `x = a and b or c` and `x = not a or b or c` make the reader work out which operator binds first and what each value falls back to; write an `if`, or name the parts with locals. The checks `sh tools/setup.sh` installs refuse a commit that adds one.

For those using VSCode we recommend using this [styling extension](https://marketplace.visualstudio.com/items?itemName=Koihik.vscode-lua-format) with the configuration file in the repository named VsCodeStyleConfig.lua-format

# Contributing Assets

## Legal concerns and licensing

There is no formal organization behind Panel Attack and there is none who possesses Panel Attack, it is the collective work of many individual contributors. This has legal implications when it comes to using assets in Panel Attack:  
We aren't lawyers but to our current understanding there are potential problems with the project not being able to act as a juridical person for the purpose of holding or buying copyright of assets or even being legally competent to sign any contracts.

Additionally Panel Attack is a project in the spirit of free open source software and no asset added to the project should make future users and contributors liable to consequences from using assets with unclear license status.  

Thus, in order to protect the project and its contributors, all new assets must be licensed under the [CC BY-NC-SA](https://creativecommons.org/licenses/by-nc-sa/4.0/) or a more permissive license of irrevocable nature. We do not accept CC licenses using the ND (no derivatives) clause as we feel this restriction to be too limiting for the nature of the project.

## Technicalities

Please ensure the following requirements are met for submitting pull requests containing assets:
- All assets are mentioned by file path and name in the repository's license file with the correct license and copyright holder
- All assets additionally have the license and copyright notice stored in their metadata
  - If the copyright holder provided a link to their web presence, it has to be included in the metadata as well
  - For music only:
    - Music should additionally include a title and artist in the respective metadata fields
    - If music was created specifically for use in Panel Attack it would be appreciated if the metadata also contained a link to the Panel Attack website

Project files with the purpose to facilitate the creation of future derivatives are to be submitted to the [panel-attack/panel-attack-resources](https://github.com/panel-attack/panel-attack-resources) repository.

### How to include metadata

This can prove to be a bit finnicky so this section should provide a bit of guidance on how to include metadata.  
This is no legal advice.  
Please note that the CC project recommends creators using CC licenses to provide verification info on their own webpage which goes beyond the recommendations here, see [here](https://wiki.creativecommons.org/wiki/Web_Statement) for more information.

#### Images

There is an entire jungle of possible metadata for images, depending on their format, what they were created with etc.  
To guarantee that the metadata is visible in common software, it is recommended to use the ISO standard [XMP](https://en.wikipedia.org/wiki/Extensible_Metadata_Platform).  

##### Minimal metadata

To do these contribution guidelines justice, images should include in their XMP metadata the tags at the minimum
- `dc:Creator` to indicate the creator
- `dc:Rights` to indicate the copyright of the creator, year of creation and the license the artwork is available under
- `dc:Contributor` to indicate additional contributors in case of a collaborative work

##### Creative Commons metadata

In case of a CC license, additionally the minimum of these fields should be set:
- `cc:License` should contain only a link to the relevant CC license
- `cc:AttributionName` should contain the name the creator wishes their work to be attributed with

##### Including a web presence

For including a link to the author web presence, using the `dc:Description` field seems most suitable.

##### Example using exiftool

Using exiftool you may apply metadata in this way:
```
exiftool -XMP-dc:Creator="AuthorName" -XMP-cc:AttributionName="AuthorName" -XMP-cc:License="https://creativecommons.org/licenses/by-sa/4.0/"  -XMP-dc:Rights="Copyright, AuthorName, Year. This work is licensed under the Creative Commons Attribution ShareAlike 4.0 International License. To view a copy of this license, visit https://creativecommons.org/licenses/by-sa/4.0/"  image.png
```

In case of small files it would be appreciated if metadata added by image editors would be stripped which can be done by setting `xmp-group:all` to nothing such as `-EXIF= -XMP-xmp:all= -XMP-exif:all= -XMP-tiff:all= -XMP-xmpMM:all= `.

##### Inspecting XMP metadata

Besides exiftool you can of course use other editors and most image editing and painting tools come with that functionality to some degree.  
XMP metadata in images is human readable and typically located at the start of a file so you may also inspect them by opening an image in a text editor.  
It may look as such:

```XML
<x:xmpmeta xmlns:x='adobe:ns:meta/' x:xmptk='Image::ExifTool 13.02'>
<rdf:RDF xmlns:rdf='http://www.w3.org/1999/02/22-rdf-syntax-ns#'>

 <rdf:Description rdf:about=''
  xmlns:cc='http://creativecommons.org/ns#'>
  <cc:attributionName>JamBox</cc:attributionName>
  <cc:license rdf:resource='https://creativecommons.org/licenses/by-sa/4.0/'/>
 </rdf:Description>

 <rdf:Description rdf:about=''
  xmlns:dc='http://purl.org/dc/elements/1.1/'>
  <dc:creator>
   <rdf:Seq>
    <rdf:li>JamBox</rdf:li>
   </rdf:Seq>
  </dc:creator>
  <dc:rights>
   <rdf:Alt>
    <rdf:li xml:lang='x-default'>Copyright, JamBox, 2024. This work is licensed under the Creative Commons Attribution ShareAlike 4.0 International License. To view a copy of this license, visit https://creativecommons.org/licenses/by-sa/4.0/</rdf:li>
   </rdf:Alt>
  </dc:rights>
 </rdf:Description>
</rdf:RDF>
</x:xmpmeta>
```


#### Audio

Most audio files will use the ogg container which supports the inclusion of the metadata fields.  
Please aways use:
- `COPYRIGHT` to indicate your copyright
- `LICENSE` to indicate the CC License

and in the case of music also
- `ARTIST` and `TITLE` 

For additional information:
- `CONTACT` for contact information, usually a website or email address
- `COMMENT` to include further information

Please refer to the [official metadata documentation](https://www.xiph.org/vorbis/doc/v-comment.html) of ogg for more information.

## Coordination

Cohesiveness is a difficult task in a community of voluntary contributors but a much desired quality in a video game.

Please use the [Discord server](http://discord.panelattack.com) to coordinate with others in the #pacci channel in advance if you wish to contribute.  
