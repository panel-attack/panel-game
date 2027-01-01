# Understanding the Panel Attack Codebase (the short version)
This version seeks to be more brief and on-point for people familiar with lua/love and the game itself (as a player).  

The codebase combines code used for the client and the server. Code used by both or that is anticipated to be used by both is located in the `common` folder.  
Files in the common folder should have no references to files in the server/client folders.

The server has a separate documentation so this document mainly deals with the client architecture.

A `Scene` is the overarching concept of a thing that manages what you see on a screen, what you hear on a screen and how you can interact with that screen.  
`Scene`s are managed by a `NavigationStack` via push, pop, popToTop, popToLowest and replace operations with only the top-most `Scene` being active.

To play games, a `BattleRoom` is created in which a number of `Player`s can modify their settings and eventually all ready up.
Based on the settings of the `BattleRoom` itself, a `ClientMatch` is created which in turn creates `PlayerStack`s based on the settings of the `Player`s, forming a mostly hierarchic architecture: `ClientMatch` can be created from a `BattleRoom` and each client stack keeps a reference to its `MatchParticipant`.  
`BattleRoom`, `Player`, `ClientMatch` and `PlayerStack` are the key points with `Player` and `PlayerStack` both having base classes `MatchPartipant` and `ClientStack` that define the interface for `BattleRoom` and `ClientMatch` to use them.  

# Understanding the Panel Attack Codebase (the long version)
This is a subjective and informal take by Endaris.

## Understanding Lua and Love
In general following the sheepolution tutorial up to maybe chapter 12 is a decent idea:

https://sheepolution.com/learn/book/contents

There is also a video format but it is not as good and not maintained so use the text format.  

### Understanding Lua
If you already know some programming, you can skim some parts if you are familiar with the concepts from other languages:
- variables, if you're familiar with a dynamically typed language
- functions, if you're familiar with a language that has first class functions
- if/for, if you're familiar with any scripting or programming language

You definitely want to read up very closely on:
- tables and by extension classes; classes are not a native concept in Lua but it's possible to realize something like classes via tables
- coroutines, not used terribly often in Panel Atack but a concept that feels a bit more Lua specific

#### table
Still read the tutorial, I'll just make some additions that I personally consider interesting to know about.
A table is an array and dictionary at once and is the monolithic data type on which basically all of Lua is built.  
Functions in a "class" in Lua are ultimately just regular fields on a table that happen to contain a function.  
This means that functions can be freely overwritten on individual tables - whether that is a good idea or not is questionable but it is possible and in some cases extraordinarily useful.  
Tables are the primary way in which memory is allocated and the use of tables is to be scrutinized to some degree to keep the garbage collector happy.


### Understanding Love
Love is a game development framework that provides bindings to SDL and various other crossplatform libraries, allowing us to easily deliver the same build for every platform - provided they have the autoupdater installed in case of windows (it contains a love.exe) or love installed separately on any other OS.  

In Panel Attack, there are mainly 3 important things to understand about love:
- the gameloop
- the callbacks
- the modules

#### The Gameloop

The gameloop of love is effectively
```Lua
while true do
  love.run()
end
```

love.run is a function with a standard implementation. Panel Attack overwrites this function with a similar but for diagnosis and garbage collection purposes modified function inside of the file `CustomRun`.  
Studying either that or https://love2d.org/wiki/love.run is a great idea to get a general understanding of how the loop works.  
In the case of Panel Attack, unlike in the default version, the loop is inherently locked to a certain frame rate, ordinarily 60 FPS.  

#### The callbacks

If you looked at the gameloop, you should have noticed the somewhat cryptic seeming part with `love.handlers` and some `a, b, c, d, e, f` variables.  
This is love pumping events to its callbacks.  
Love provides a handful of useful callbacks, mostly related to user interaction such as `love.keypressed`, `love.joystickadded` or `love.resize` but also some related to things happening in the code, most prominently `love.errorhandler`.  
These callbacks are collectively executed at the start of the frame so that all inputs during the last frame are available.  
For Panel Attack, all love callbacks should be implemented in `main.lua`.

#### The modules

While love has a lot of functionality like a physics system, only some of that is used in Panel Attack.  
Love modules are loaded in `conf.lua` and only loaded modules are usable.  
Panel Attack uses most of the more standard modules. Most of these modules are quite basic with the exception of the `graphics` module which offers way more functionality than Panel Attack currently uses.  
Overall it is relatively easy to guess what a love function does if you see it in context and many of them are also wrapped inside of our own functions so that it's often not that necessary to add new calls yourself.

## Game start

Distribution and development setup differs a bit.  
In distribution Panel Attack uses an updater that fetches updates from panelattack.com and then reinitializes itself by mounting the actual game in its place. The game may then try to require the updater on its own that offers functions to check for updates or restart with a different release stream.  
The exact startup mechanism differs a bit based on the system due to specific issues, see https://github.com/love2d/love/issues/2122.

You can find the current updater at https://github.com/panel-attack/panel-updater with its own documentation.

## Broad Client Structure 

Panel Attack has many files, maybe too many and not all of them are in an intuitive place.  
At the core of Panel Attack lives the `Game` class defined in `Game.lua`.  
`Game` is practically the big global game object that has everything, is accessible from everywhere and handles the actual game loop + drawing.  
In the most recent version, Panel Attack uses a scene system governed by the `NavigationStack`.
This `NavigationStack` holds onto a table of scenes with the latest scene being the active one.
It provides various functions to alter that table to navigate between the scenes and add new ones.
A scene must be able to deal with user inputs and control audio and visuals and can have any level of complexity.  
In the current version of Panel Attack, the title screen is a single scene and so is the main menu with every menu below it, Settings included. Match setup, where characters are picked, is also a single scene (`MatchSetupScene`) for every mode, and so is ingame.  

Scenes can broadly be divided in 3 types of scenes:
- menu and configuration
- game setup
- ingame

### Menu and configuration
Menu and configuration obviously includes the main menu, options, setting your name, inputs and the replay browser.  
There is no real trick to these, it's either navigation or changing client settings.

### UI elements
Every screen is a tree of UI elements (`client/src/ui/UIElement.lua`), and every element follows these rules:
- **Layout.** An element's place and size come only from the layout solver (`client/src/ui/LayoutSolver.lua`): code reads them from `layoutRect`, the last layout's result, and never computes or writes them itself. An element sits in its parent's flow unless its rules make it float; only what overlaps others or sits outside the flow floats.
- **When to lay out.** A layout solves only a tree that changed since the last one. Change rules or children in response to an event (input, a data change, a new screen), never every frame, and never during a layout or a draw. The owner of a tree lays it out in its update or in response to an event, never while drawing.
- **Scrolling.** An element whose rules clip scrolls the children in its flow: `setScroll` and `scrollChildIntoView` move where they are drawn and touched inside its rect and never lay anything out. It draws the theme's ScrollCue style on each side its content continues past.
- **Drawing.** Drawing reads state and never changes it or lays anything out; an animation moves what is drawn rather than the layout, and starts once a layout has given it any size it depends on. A class whose elements a theme can restyle names a UI style file in `uiStyle`, which draws over the element's layout rect (`client/src/ui/UIStyle.lua`); a class that names none draws itself in `drawSelf`. The element's update loads the file and keeps it the current theme's, so an element is updated before it is first drawn.
- **Input.** An element acts on input in three ways and no others: `handlePress` for presses it reads itself, such as the directions, `activate` for what a select, a click or a tap on it does, and `back` for what a back does. What an element controls, such as a setting or the screen shown, changes only there, never because the element was selected, focused, updated or drawn.
- **Focus.** Focus is where presses go. Every input source (`client/src/input/InputSource.lua`) has a focus of its own: an element gives it to another with `focusChild`, and the other gives it back with `resignFocus`. Something always has the focus, the scene's root when nothing else does. The scenes shown are one tree, and a source's presses go to the front one in which that source or any player has focused something, so an overlay any player has the focus in takes everyone's presses. Once a frame the scene offers each source's presses to the element with its focus and on up through the elements that focused it until one uses them (`dispatchPresses`); an element never reads a press anywhere else. An element with a selection, such as a menu or a grid cursor, focuses what it has selected: in `onFocus` when it gets the focus, and again whenever the selection changes while it has it. `onFocusLost` tells an element the focus left it.
- **Touch.** A touch released inside the element it landed on calls the same `activate` (`client/src/ui/touchHandler.lua`). `onTouch`, `onDrag`, `onRelease` and `onHold` are only for a touch that drags or holds.

### Game Setup
Game setup includes every menu that prepares a game and has players select their preferred settings before starting the game. So anything that lets you select speed, difficulty, level or character belongs to this.  
What is important to know is that all scenes belonging to these work with a `BattleRoom`.  

#### BattleRoom
The `BattleRoom` is the unified representation of game setup and the life cycle of a set of `ClientMatch`es. A `BattleRoom` may have one or more `MatchParticipant`s, it will always hold the constraints of the game mode the game is being set up for in its `mode` field and it generally governs everything about the experience of setting up and coordinating switches between setup scene and game scene to run a sequence of matches.  
If online, the BattleRoom attaches each player to the `NetClient` which handles sending and receiving of network messages to update `MatchParticipant` settings and is also responsible for starting the game once everyone is ready.  

##### ChallengeMode
`ChallengeMode` inherits `BattleRoom` in order to control the life cycle of a set for its own purposes.  

#### MatchParticipant
The `MatchParticipant` represents the abstract concept of a participant in a `BattleRoom` that has a range of settings and can create a `PlayerStack` or `ChallengeModePlayerStack` with those settings.  
Alongside these settings the `MatchParticipant` also tracks data such as their win count.  
The `MatchParticipant` implements the outlines of an observer pattern to allow other objects to subscribe to updates on the settings of the `MatchParticipant`. 

##### Player
A `Player` is the specialization of `MatchParticipant` that represents (human) players with the full set of settings to create an actual `PlayerStack` that wraps a instance of the engine.  
They support a lot more settings and can be flagged as `isLocal = false` to mark them as remote players that get updated via the `NetClient`. Respectively, local players will send changes of their settings to the server by having the network components subscribe to the `Player`'s settings, keeping the `Player` decoupled from all network activity.

##### ChallengeModePlayer
A `ChallengeModePlayer` is the specialization of `MatchParticipant` that represents the opposing player in a `ChallengeMode` to create a `ChallengeModePlayerStack` that is driven solely with an `AttackEngine` and a `Health` engine.  
As they are mainly managed by the `ChallengeMode` itself they only implement the bare minimum to interface with `BattleRoom` and `ClientMatch`.

### Ingame
All actual ingame happening are operated on a `ClientMatch` that runs a certain number of `ClientStack`s belonging to `MatchParticipant`s.  
For every single game a new `ClientMatch` and new `ClientStack`s are being created - the `ClientMatch` based on the game mode and the `ClientStack`s based on the settings of the `MatchParticipant`s.

## The engine

The engine is located in the `common/engine` directory.
While currently only in use by the client, the goal is for the engine to become an independently versioned component that can be used by client and server alike, in the latter case for example to validate scores for online leaderboards.
The bulk of the game physics lives inside the `Stack` class which is defined in `Stack.lua` and derives from the conceptual minimum `BaseStack` a table needs to implement to be run by a `Match`.  

The client wraps engine classes like `Stack` and `Match` with its own `PlayerStack` and `ClientMatch` classes and registers callbacks to a set of predefined signals to add graphics and sound functionality to the raw physics as well as the actual input mechanism.

The goal is for the engine to be entirely pure and not using love so that the server can run the engine as well, e.g. for validating online Time Attack scores for a leaderboard.
At the time of writing, the remaining dependencies on love are `love.timer`, `love.math` and, in `Puzzle.lua`, `love.data`.

### Stack.lua
`Stack.lua` contains the code for construction of `Stack`s, running them, performing rollback, creating new rows and most of the physics that is not directly related to the behaviour of an individual `Panel`.  

### Panel.lua
The behaviour of individual `Panel`s is recorded in `Panel.lua`. Each panel on its own represents somewhat of a finite state machine that changes state based on its own state and the state of the panel below.  
However, the only state transformations for panels governed in this are those that happen passively and without player interaction.  
Via player interaction there are 2 more transformations possible that are handled on the `Stack` level instead of the `Panel` level:
- getting swapped (this is in `Stack.lua` again)
- getting matched

### checkMatches.lua
This file contains the entire routine for checking if there are any matches on the board.  
As a natural extension of that, it is also responsible for transforming garbage panels into regular panels and fetch new colors for that purpose from the stack's `panelSource`.  
Effectively it is just a small collection of `Stack` functions, isolated for better orientation within the repository.

### PanelGenerator.lua
In this file lives the Panel Generator which provides functions to generate panels for a certain seed via a pseudo random number generator and assign possible metal placements for these panels.

### client/src/PlayerStack.lua
The client-side wrapper for the engine `Stack`.

### client/src/network/PlayerStack.lua
This small bit covers input-related functions of PlayerStack that have input activity such as taunt or sending inputs that - in case of online play - are also forwarded to an opponent.  
Ideally the input and network parts should get separated at some point.

### GarbageQueue.lua
The garbage queue defines the how garbage is treated when being sent from a stack as well as when being sent to a stack.  
Garbage queues act as the primary mechanism for Stacks to indirectly interact with other Stacks by having the governing Match transfer garbage from one Stack's outgoing garbage queue to another Stack's incoming garbage queue.

The workings of the garbage queue are explained in [GarbageQueue.md](GarbageQueue.md).

### GarbageRouter.lua
Moves every match's garbage from the stacks that send it to those it lands on, and rolls back the stacks it landed on wrongly because inputs arrived late.

### AttackTurns.lua
Decides which opponent each attack of a stack goes to. The docs of its functions say by which rules.

### MatchServerConnection.lua
Connects an online match to the server, which passes on everyone's inputs in bundles.

### server/Game.lua
Runs an online match on the server, which passes on inputs and never simulates it. The `Room` that holds it decides who plays and when a match starts.

### client/src/graphics/Telegraph.lua
The telegraph is the visual representation of a Stack's outgoing garbage queue. It is only present if the Stack also has a target for its garbage.

### SimulatedStack.lua
A fake stack based on `BaseStack` that can sport an AttackEngine and/or a HealthEngine to mimic a player without actually dealing with any of the complexity a fully fledged CPU player would require.  
Its graphics are provided by the client's `ChallengeModePlayerStack`.

### Match.lua
A match creates and runs the stacks, holding and applying the concrete game settings that aren't on `Stack`.  
As the controlling entity, the match is supposed to control all behaviours that involve more than one stack, such as determining whether a stack needs to save rollback copies or determining a winner.  
There are still some interactions inside of `Stack` that I would rather see on `Match`, such as determining if shock panels should be in the game via a different avenue than levelData itself.
The match will continue running stacks until one of its match end conditions is met (see section below about GameModes).

### client/src/ClientMatch.lua
The client-side wrapper for the engine `Match`, providing graphics on top of the raw physics work done by match.
Some parts of rendering are instead taken care of by the scene running the Match and in the future it should ideally be most or all of it.

### client/src/music/MatchSoundCoordinator.lua
Every `ClientMatch` has one from its start. It decides everything that is heard of the match, sounds and music, and plays it on the `SoundController`.  
It gives every stack a `StackSoundRecorder`, which listens to the engine and notes what happened on the stack each frame. Once all stacks have run, the coordinator goes through those notes and plays what should be heard.

### GameModes.lua

This effectively holds presets for existing game modes in the game.  
In addition to game mode defining settings, they also name the scene to use for the game in `gameScene`.
A `GameMode` is mainly defined by its `stackInteraction` and its `matchRules`, the latter defined in `common/data/MatchRules.lua`:  

#### Stack Interactions
Defining how the stacks interact with each other.  
The currently possible settings are  
- NONE, if garbage is not sent anywhere, nor is any received
- VERSUS, if garbage is sent to another stack and received from another stack
- SELF, if garbage is sent to yourself
- ATTACK_ENGINE, if garbage is sent by an attack engine

#### Match end conditions (`matchEndConditions`)
These define when the match stops running its stacks.  
- STACKS_ACTIVE, the match ends once at most the given number of stacks is still running
- TIME_LIMIT, the match ends once the given time is up

#### Stack win conditions (`stackWinConditions`)
These define a set of zero or more conditions that cause a `Stack` to stop running once all of them are met.  
The currently possible settings are  
- MATCHABLE_PANELS, if there are no remaining panels of color 1-8
- MATCHABLE_GARBAGE_PANELS, if every garbage block on the board was hit; clear puzzles no longer use it, it stays for replays recorded with it
- GARBAGE_BUFFER_EXCEEDED, if a hit needs more garbage panels than the panel source's buffer holds
- CHAINS and COMBOS, if the given number of chains or combos of each given size were made
- SCORE

#### Stack over conditions (`stackOverConditions`)
These define a set of zero or more conditions that cause a `Stack` to go game over as soon as one is met.  
The currently possible settings are  
- HEALTH, results in game over if `health` reaches the given value
- SWAPS, results in game over if the amount of available swaps for a puzzle has been used up
- CHAIN, results in game over if the active chain was dropped
- GOALS_UNREACHABLE, results in game over if the board no longer holds the panels a remaining goal would need

#### Match win ruleset (`matchWinRuleset`)
This is an ordered list of criteria that determine a winner between multiple Stacks inside a Match. Each entry pairs a criterion with an order (`LOWEST` or `HIGHEST`).  
The currently possible criteria are  
- GAME_OVER_CLOCK, the stack that stayed alive longest wins
- SCORE, the stack with the highest score wins
- TIME, the stack with the fewest confirmed inputs wins

The ruleset is evaluated in order until a single winner is left or no entries remain, which may result in a tie.  
Example:  
In a hypothetical 99999 point race capped to 10 minutes with the ruleset { SCORE, GAME_OVER_CLOCK, TIME }, player 1 and player 2 manage to reach 99999 points before time is up, player 3 self destructs at 72000 points before time is up while player 4 only manages to reach 43000 points when time is up.
First SCORE is evaluated. Player 3 and player 4 are both eliminated as potential winners because player 1 and 2 beat them in points.  
Second GAME_OVER_CLOCK is evaluated. Both player 1 and 2 finished in a winning state so they aren't game over, they are still tied.  
Finally TIME is evaluated, player 2 has fewer confirmed inputs than player 1 so they are determined winner.  
In the future each condition should also act as a tiebreaker so that player 3 would be determined to beat player 4 because they win in the score win condition.

All three criteria are used by the presets in `GameModes.lua`.

#### Stack behaviours
Stack possesses certain behaviour flags under its `behaviours` table that can toggle major functions, defined in `common/data/StackBehaviours.lua`.  
Currently available toggles are  
- passiveRaise, controls if the Stack will passively rise from the bottom
If disabled, the player cannot lose health from being topped out.  
Manually raising while topped out still takes health once there is no stop time left.
- allowManualRaise, controls if Raise input can be used to manually raise the stack
- swapStallingMode, controls how swaps are treated with respect to stalling passive raise
- swapStallingPunish, controls how much health is deducted for stalling swaps
- delaySimulationUntil, delays the simulation until the first swap, the first input or the end of the countdown

Stacks start with `StackBehaviours.getDefault()`, overridden by `matchRules.stackSetupModifications.behaviours`.  
At the moment that table is only filled by `Puzzle:toGameMode`, as different puzzle types have different needs for these (e.g. clear puzzles needing death).

### Summary

As a short version for understanding "roughly" what is going on as part of a single player match:  
Inside of a `BattleRoom`, after the `Player` has readied up a `ClientMatch` is being created and started.  
In the start process, the `Match` creates the engine `Stack` based on the `Player`'s settings and `Player:createClientStack` wraps it in a `PlayerStack`.  
Every frame, `ClientMatch:run()` is called on the game scene which in turn runs the engine match and the `Stack`s.  
`ClientMatch:recordInputs` takes what `PlayerStack:readControls` encodes from the player's input configuration (kept up to date by `inputManager.lua`) and injects it into the `Stack`'s `confirmedInput` via `receiveConfirmedInput`, or hands it to the match's connection online.
`Stack:run` applies the inputs as part of `Stack:runPhysics` and advances its state by one frame.  
If you read the comments for `Stack:runPhysics`, you may notice a suspicious absence of phase 1 and 2, mostly because they already got extracted into separate functions.

### Replays and Interoperability

common/data defines some classes and functions that serve as interop between server and client.

Currently these are:
GameModes, InputCompression, JsonSafePrecision, KeyDataEncoding, LevelData, LevelPresets, MatchRules, ReplayV3, StackBehaviours and TouchDataEncoding.  
The older ReplayV2 and ReplayV2Player live in common/compatibility.

If client or server have further needs than these classes provide, they should generally aim to create their own components that do not inherit from these to guarantee that client and server internals can be edited and refactored without impacting networking.

Besides these standard formats that are used in communication, both client and server implement an abstraction layer called ClientMessages or ServerMessages respectively whose sole responsibility it is to convert incoming messages to a format the recipient understands.

The server's ClientMessages respectively convert messages sent via common/network/ClientProtocol while the client's ServerMessages do the same for messages as defined in common/network/ServerProtocol.

Likewise these abstraction layers exist to remove the networking component from client/server internals to allow for easy and relatively worry-free refactoring.


## The user interface

Everything is organized within a composite tree of `UIElement`s under each scene's `uiRoot`, and everything is navigable with touch (shush replay browser).  
Each part is documented where it lives:

- Elements, drawing, input and focus: the class docs of `client/src/ui/UIElement.lua`
- Layout: `client/src/ui/LayoutSolver.lua`, with `client/src/ui/Layout.lua` building the rules
- Keys: `client/src/input/InputSource.lua` and `client/src/input/UIKeyPress.lua`
- Touch and mouse: `client/src/ui/touchHandler.lua`
- Animation: `client/src/graphics/Animator.lua`

### UIElement composite

There are some generic UIElements with very basic functionality such as Button, Label, Slider, PopupPicker.  
There are some UIElements for layouting such as StackPanel or ScrollContainer.  
There are some rather specific UIElements for certain purposes such as LevelSlider or ConnectionWarning.  
You may find some of these to be rather unfit for the general purposes their names imply and some are in need of a rewrite.

If you can, don't use `Menu` for now, a menu redesign is planned and it will likely die with it.  

## Localization

We have a cool localization.csv file. In the first column is the codename of a string, then the traductions into the different languages.  
When adding text to the game, we can reference it by `loc(codename)` so that the loc function can automatically fetch the correct string based on the language configuration.  
For text that is properly embedded within the new UI structure, `Label`s are used for display. `Label` possesses a `translate` attribute that defaults to `true` if not explicitly passed as `false` so that the codenames for the strings can often be passed directly.  
If there are placeholders in a localized string, the `replacements` field can be passed with the values that should be used as replacements.  
If you add new localization entries please make sure to **always** add them at the bottom. There is a google doc we pull from where non-developers can submit changes / new localizations and it spoils any syncing attempt if we get new entries in the middle of the file.

## Mods and Assets
The default assets can be found in the `client/assets folder`.  
`client/assets/default_data` contains mods that ship with the game while the other directories contain fallbacks for user mods that don't provide certain assets.
Each graphic asset type has its own class in `client/src/mods`: `Character.lua`, `Panels.lua`, `Stage.lua` and `Theme.lua`, based on `Mod.lua`.  
Loading is handled by `CharacterLoader.lua`, `PanelLoader.lua`, `StageLoader.lua` and `ModLoader.lua`.
Loading of characters and stages is described in the next section. Panels always get loaded fully due to their small size and only a single theme can be fully loaded at a time.  
For characters, panels and stages, a table with id by index and a table with the actual mod by id is created for global access.  

### Mod loading
PA has a (still experimental) `ModController` component that tries to automatically load balance the loaded mods.  
`ModController:loadModFor` is a function that lazy loads a mod for a certain user (this can be a player or match) and holds a table with mods that have been loaded.  
Additionally each mod also holds by who it is loaded via weak tables.  
The `ModController` tries to unload any mod not associated with a certain user during its updates, keeping asset use low.  
By matches and players asserting proper claims via `loadModFor`, it is ensured that mods are not released while they are still in use.

## Utilities

Panel Attack uses various more or less generic helpers to deal with things.  
These are a bit strewn all over the code base so I'll summarize them here.

### client side

Client side helpers are considered that because they innately rely on love functions and thus aren't usable by non-love components like the server.

#### FileUtils.lua

Provides various helper functions around I/O access using the love.filesystem module.


#### BarGraph.lua

Draws a bar graph used for per frame value display when the "Show Runtime Graph" debug setting is enabled (see RunTimeGraph.lua)

### common

This includes some helpers written for Panel Attack but also third party libraries.

#### tableUtils.lua
A collection of functions specifically to work with Lua tables.

#### util.lua
A rather random assortment of utility functions.

#### class.lua
Allows us to pretend that tables are classes.  
Defining a class such as
```Lua
Sample = class(function(self, sampleNumber)
  self.msg = "I'm a sample nr " .. sampleNumber
  -- do something with your args
end)
```
allows us to create a table as specified in the function passed as an argument to class:
```Lua
local samples = {}
for i=1,5 do 
  sample[i] = Sample(i)
end
```
Additionally we can create class functions like this:
`function Sample.someFunction() end`  
Note that class functions innately cannot be local because they are defined on the table and therefore have their scope defined by the table itself.  

Classes support inheritance for their constructor. A child class that overwrote a parent function can still call it as `Parent.someFunction(self)` or `Class.super.someFunction(self)`.

#### Queue.lua and by extension server_queue.lua

A queue is a numerically indexed table that works via the first-in-first-out principle.  
Other than a regularly indexed table it cannot be iterated with ipairs as it does not shift queue entries down by an index after removing an element. This is mainly a performance concern as `table.remove(t, 1)` is quite expensive performancewise on bigger tables.  
On any persistent table within engine that has entries removed from the front, `common/lib/Queue.lua` should be used.  

`client/src/server_queue.lua` uses a similar approach albeit under the premise that elements may get removed from anywhere in the queue, not just the front. The name is misleading and mostly owed to the original creation for queueing incoming server messages.

## Libraries

Panel Attack has picked up some libraries for various purposes, below a short summary what each can be used for and is being used for.

### lsqlite

This is currently only used on the server.  
With the lsqlite library we can access a sqlite database to persist and query data relevant to the server.


### dkjson.lua

An external library for serializing lua tables into json-like strings and vice versa. Don't touch this. This supports some cases that don't fulfill the .json spec and "fixing" those cases would break any mods "relying" on these behaviour quirks.

### simplecsv.lua

A csv parser, only used by the server. For the leaderboard if I recall correctly.
Avoid requiring this anywhere else, we'll only want .json or .sqlite as future file formats.

## Server

See README in server folder

## client/src/network

The network folder primarily hosts files that deal with network on the client side.  
This may include network components of classes that are not primarily network oriented.  

### ServerMessages.lua

Provides sanitization in format for messages the server may send to the client.  
Along with ServerProtocol.lua this serves as an extra level of abstraction so that the client internals don't have to match whatever the server sends.

### LoginRoutine.lua

Provides a coroutine wrapper for the login process.

### Request and Response

Generic classes for network requests.  
Get a request message from `ClientProtocol.lua`.  
Send it off with `TcpClient:sendRequest`.  
If the request has an expected response, this will return a Response table that can be polled via `tryGetValue()` until a response was received (or a timeout was met).  
See the comments for `Response:tryGetValue()` to see how to interpret return values.

### TcpClient

Where all the network magic actually happens. Uses luasocket.

### MessageListener

Hands the messages of one server message type to its subscribers.

### NetClient

Hands the server messages on the TcpClient's incoming message queue to MessageListeners in the order they arrived.  
Its state (lobby, room, match, or leaving a room) decides for each message whether it is handled, kept for a later state,  
or dropped as left over from a room or match the client is done with.  
Responses to requests stay in the queue for the Response waiting on them.

## common/network

### ClientProtocol.lua

Presents getters for all messages the client may proactively send to the server.  
This is supposed to be the API for the client to communicate with the server with no client dependencies.

### NetworkProtocol

Contract between client and server for message types and protocol version.

### ServerProtocol.lua

Presents getters for all json messages the server may send to the clients.  
This is supposde to be the API for the server to communicate with the client with no server dependencies.