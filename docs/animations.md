# Animation Loader JSON Documentation

## Scenes in a theme

A theme keeps its animation files in its `scenes` folder, named after the screen that draws them, e.g. `scenes/TitleScreen.json`. Image paths and file refs in them are relative to the theme folder, so a scene can draw the theme's other images, e.g. `background/main`, as well as its own, e.g. `scenes/Gear0`.

The title screen draws its title image if the theme has one, then `scenes/TitleScreen.json` on top if the theme has it, each covering the screen. Either can be left out, so a title scene that draws the whole screen can bring its own background and the theme can leave out the title image. With a title scene, the title screen also draws the logo of `UIStyles/TitleLogo.json` over "press start".

The main menu draws `scenes/MainMenu.json` in place of the main menu background image (`background/main`) if the theme has it, and the image otherwise, as a stage draws its `background.json` in place of its background image. The other menus still draw the image, so keep it.

A scene is laid out in the game's own 1280x720 canvas units, never laid out smaller and scaled up, so its art lands on the canvas's pixels. Its file draws exactly one top-level drawable: a container with `"size": {"width": 1280, "height": 720}`, at 0,0 and with no `xScale` or `yScale`, holding everything the scene draws. Templates (`templateOnly`) may sit beside it, since they aren't drawn. A scene file without that container stops with an error naming the file. Files a scene imports with `ref` don't need one.

## UI styles in a theme

A theme keeps the look of its UI elements in its `UIStyles` folder, one animation file per kind of element, named after it, e.g. `UIStyles/ButtonMenuItem.json`. The default theme has a file for every element. A theme without a file for an element gets the default theme's file, so a theme only has files for the elements it wants to look different. A file the default theme doesn't have is no element's, so the theme can't be used, and the game lists it with the theme's other problems when it starts.

Image paths and file refs in a file are relative to the folder of the theme the file is in. An image or file a theme's own file names that the theme doesn't have comes from the default theme at the same path, so a theme can change a file and keep the default theme's images.

A UI style file draws over one element's rectangle on screen, which the game lays out. Its file has exactly one top-level drawable, a container that is that rectangle: the game gives it its size and place, so it can't have a `size`, `position`, `parentAnchor`, `filePath` or `type`. Templates (`templateOnly`) may sit beside it. Everything inside the container is placed from the rectangle's top left, and a shape or sliced image with no `size` fills the rectangle (see `type`).

A few files are sized instead, marked so in the table below: their container gives its own `size`, which it must, and the file is laid out at that size, then drawn scaled down evenly to fit the element's rectangle, centered in it, and never scaled up past its size. Such a file is drawn the way a picture is, for art whose parts have to keep their size against each other, such as a logo. No other file can give its container a size.

The file doesn't know how big the rectangle is, and the same file is drawn over rectangles of different sizes. A drawable that belongs at the rectangle's right or bottom, or part of the way along it, is placed with `parentAnchor`, and one that fills the rectangle is kept inside its sides, or outside them like a frame, with `inset`.

```json
{
  "drawables": [
    {
      "id": "Root",
      "children": [
        {"type": "SlicedImage", "filePath": "menu/Frame", "slice": [38, 38, 38, 38], "inset": -18},
        {"filePath": "menu/Gear", "parentAnchor": [1, 0.5], "anchor": "center"}
      ]
    }
  ]
}
```

When the game starts it checks every theme's files without loading their images. A theme with a file that breaks these rules, can't be read or names an image neither theme has can't be used, and the game lists it at startup with the file and the reason, as for other mods. Only the current theme reads its files and loads their images, each file the first time one of its elements is drawn.

```json
{
  "drawables": [
    {
      "id": "Root",
      "children": [
        {"type": "Rectangle", "color": [1, 1, 1], "alpha": 0.15},
        {"type": "Rectangle", "lineWidth": 1, "color": [1, 1, 1], "alpha": 0.15}
      ]
    }
  ]
}
```

The elements drawn from a UI style file, and the states each can be in:

| File | Element | States |
|---|---|---|
| `ButtonMenuItem.json` | A row of a menu that is a button, such as the main menu's | `default`, `selected` (the menu's selection is on the row), `pressed` (a touch or click is holding the row down), and `warning`, `warningSelected` and `warningPressed`, each the state before it while the row warns that running it can't do what it does yet, such as the input configuration's back row while a configuration is incomplete; `own` (the player's own row, such as theirs in the online lobby) and `setBack` (the row can't take part in what is happening) |
| `PillMenuItem.json` | A small rounded button in a row of them that wraps, such as a filter a replay search uses | `default`, `selected` (the menu's selection is on the row and on the button), `pressed`, `setBack` |
| `ButtonGroupMenuItem.json` | A row of a menu that sets a value by picking one of a group of choices | `default`, `selected`, `pressed` |
| `SliderMenuItem.json` | A row of a menu that sets a value with a slider | `default`, `selected`, `pressed` |
| `SwitchMenuItem.json` | A row of a menu that switches something on or off | `default`, `selected`, `pressed` |
| `KeyBindingMenuItem.json` | A row of the input configuration that sets the key for one input | `default`, `selected`, `pressed` |
| `ModMenuItem.json` | A row of mod management, one folder or mod | `default`, `selected` (the selection is on the row, or the row is picked up to be moved), `pressed`, `setBack` (the row is outside the folder of the row being moved) |
| `ModMenuItemGrip.json` | The grip at the left of a mod management row that the row is dragged by | `default`, `moving` (its row is picked up) |
| `ModMenuItemChevron.json` | The arrow of a mod management folder row | `default` (the folder is closed), `expanded` (it is open) |
| `MenuItemBadge.json` | The badge at a menu row's right with a short text in it: a box as high as the row for a value, such as a best score, or a pill as high as its text for a note | `default` (a box), `dashed` (a pill noting what the row is for, such as Developer's "Debug only" or a challenge sent), `highlighted` (a pill for something the player is asked to answer, such as a player who wants to play) |
| `MenuItemCheck.json` | The check at a menu row's right marking it the picked one of the rows beside it, such as the language in use | none |
| `TopBarPath.json` | The pill behind the names of the menus above the current one and its heading, at the top of a menu screen, and behind a prompt that names what holding a button does | none |
| `MenuCard.json` | The panel pinned between a menu screen's top bar and its rows showing what the open menu is about, such as Training's pattern | none |
| `MenuCardTile.json` | The tile behind one number of a menu screen's card, its caption over its value | none |
| `ChallengeStagePip.json` | One stage of a Challenge run on an opened difficulty's card | `won`, `current` (the stage the run is on), `ahead` |
| `TrainingPatternPicture.json` | The well on Training's card behind the picked pattern's garbage, which the character's garbage art draws over | none |
| `ReplayCardPlayerDetails.json` | The fill behind one player on the replay browser's card: their character's icon, their name and their details in a line | none |
| `ReplayWonChip.json` | The chip at the right of the player who won on the replay browser's card | none |
| `Notification.json` | The card of a message that slides in from the right edge, and of a hold that opens a bug report | none |
| `BackingPanel.json` | The box every other file's boxes are made of, from its templates `Box`, `BoxRim` and the fully round `Round`, and itself the dark panel under text that sits on a menu's background or a match's stage: System info's lines, the input configuration's section headings, a match's time, win counts and result, and the names below small stacks | none |
| `PuzzleGoalDisplay.json` | The box beside a puzzle with what it asks for | `default`, `highlighted` (just after the puzzle starts) |
| `PuzzleHelpDisplay.json` | The box beside a puzzle with its help text and hints | none |
| `PuzzleHierarchyDisplay.json` | The box naming the sets a puzzle is in | none |
| `ConnectionWarning.json` | The box with everyone's ping when players are challenged | none |
| `MenuPageRowsArea.json` | The room holding a menu screen's card over its rows | `default`, `table` (the card heads a table whose lines are the rows, such as the online leaderboard's: the plate under the card and the rows) |
| `LeaderboardHeader.json` | The bar naming the columns of the online leaderboard's table, pinned over its lines on the table's plate | none |
| `LeaderboardMenuItem.json` | A line of the online leaderboard's table or of the results of a free for all match, on the table's plate | `default`, `shaded` (every other line), `own` (the player's own line), `selected`, `pressed` |
| `TabsMenuItemFrame.json` | The selection's frame over a row of tabs, such as the online screen's, drawn over the picked tab too while the selection is on the row | none |
| `MenuButtonGroup.json` | The well a menu row's group of choices sits on | none |
| `MenuButtonGroupChoice.json` | One choice of a menu row's group | `default`, `pressed`, `picked` (it is the group's chosen one), `pickedPressed`, as a button's |
| `MenuButtonGroupDivider.json` | The line between two choices of a menu row's group, drawn only while neither choice beside it is picked; it has no width, so a drawable at its left edge reaches into the choice after it | none |
| `MenuSwitch.json` | The switch of a menu row that switches something on or off | `default` (off), `on`, `pressed` (off, and a touch or click is holding it down), `onPressed` (on, and a touch or click is holding it down) |
| `MenuSliderBar.json` | The track of a menu row's slider and of how far a hold is | none |
| `BarPart.json` | A part of a bar, drawn over only that part of it | `held` (how far a button is held), `timeSurvived`, `garbageSent`, `boost` (what a boost added), `average` (a line at the average), `unchanged` (the area around it in which no boost changes) |
| `PlaceBadge.json` | The place a player finished a match in | `default` (from the fourth place on), `first`, `second`, `third` |
| `MenuSliderFill.json` | The part of a menu slider's track filled up to its value, with the knob at its end | none |
| `KeyBindingKey.json` | The pill of a key row that shows its key | `default`, `waiting` (the row waits for its new key) |
| `FieldMenuItem.json` | A row of a menu holding a field the player types into, such as the online ID | as `ButtonMenuItem.json`'s |
| `InputField.json` | The field of such a row, which the player types into | `default`, `editing` (the player is typing into it) |
| `PopupPickerMenuItem.json` | A row of a menu that sets one of a list of values with a picker opening the list, such as the theme | as `ButtonMenuItem.json`'s |
| `PopupPicker.json` | The closed picker of such a row, showing its value | `default`, `pressed` (a touch or click is holding it down), `open` (its list is open) |
| `PopupPickerIndicator.json` | The mark on a closed picker that it opens a list | none |
| `PopupPickerList.json` | The panel behind an open picker's list of choices | none |
| `HintBar.json` | The bar along the screen's bottom, over every scene, naming the buttons that do what the scene shown offers | `default`, `hidden` (the player last used a device it names no buttons for, such as touch, or it shows buttons to tap) |
| `HintButton.json` | A button a touch player taps in place of a hint, such as Pause in a match | as `Button.json`'s |
| `HintGlyph.json` | One key or controller button on the hint bar, its name on it | `keycap` (a key), `controllerButton` (a controller's button) |
| `InputDeviceCard.json` | The card asking the players at this device to hold a button of what they play with | none |
| `ReadyMenuItem.json` | The row of a player's character select column that makes them ready | `default`, `selected`, `pressed`, `ready` (the player is ready), `readyPressed` (ready, and a touch or click is holding it down) |
| `ReadyCheck.json` | The check after the title of that row, and over an opponent's Ready | `default`, `ready` (the player is ready) |
| `ModTile.json` | One character, stage or set of panels of a character select picker | `default`, `picked` (the player has it), `selected` (the selection is on it), `pressed` |
| `OpponentCard.json` | One player of the character select's list of everyone who sets up their match elsewhere, under the art of their character and stage on a card | `card`, `readyCard` (a card whose player is ready), `row` (one line, where the cards don't all fit), `readyRow` (a row whose player is ready) |
| `RoundIconButton.json` | A round button showing a menu icon, such as the top bar's back arrow for mouse and touch | as `Button.json`'s |
| `ScreenBar.json` | A bar across the screen holding what stays put while a list scrolls behind it, such as the input configuration's buttons over its key rows | none |
| `ScrollCue.json` | The cue drawn along a side of a list that has more past that side | `top`, `bottom`, `left`, `right` (the side more continues past) |
| `ImageButton.json` | A button showing a picture, such as a configuration of the input configuration's group | as `Button.json`'s |
| `TitleLogo.json` | The logo on the title screen over "press start", as large as fits the space above it. Sized: the default theme's is 584x416 | none |
| `Button.json` | A button | `default`, `pressed` (a touch or click is holding it down), `picked` (it is the chosen one of the buttons it is shown with, such as the On of an Off and On pair), `pickedPressed` (it is picked and a touch or click is holding it down) |

A row's file draws only the row; the picker, group of choices, slider, switch or key on a setting row draw themselves. A row is `pressed` only while a touch holds the row itself, outside its control. Button, key binding, switch, picker, field and mod rows take a tap on themselves, so they are pressed; slider, group and tabs rows take none, so they never are. The default theme's setting row files import the button row's art with `{"ref": "UIStyles/ButtonMenuItem.json#Root"}`, so every row of its menus looks the same. A ref is read from the theme of the file it is in, so a theme with only its own `ButtonMenuItem.json` still has the default theme's setting rows. A theme that gives all its rows a new look writes each row's file, and its setting row files can import its own `ButtonMenuItem.json` with the same ref.

A `Button.json` that leaves out `picked` or `pickedPressed` draws only its `children` on a button in that state, so a theme with its own file writes all four.

An element is in one state at a time, such as `default` or `selected`; the game decides which, and each kind of element has its own list of states. The top-level drawable can hold drawables for each state in `states`. Its `children` are drawn in every state, and after them the drawables of the state the element is in. A state's animation tracks start from their first step each time the element enters the state and stop when it leaves, except for a drawable two states share: one written the same, with the same `id`, in both states' lists is kept as it is when the element changes between them, so its tracks keep running. The same `id` written differently in two states is an error naming the file, the id and the states. A state can be left out, and then only the `children` are drawn in it. Drawables for a state the element doesn't have stop with an error naming the file and the state.

```json
{
  "drawables": [
    {
      "id": "Root",
      "states": {
        "default": [
          {"type": "Rectangle", "color": [1, 1, 1], "alpha": 0.15}
        ],
        "selected": [
          {
            "type": "Rectangle", "color": [0.6, 0.6, 1], "alpha": 0.65,
            "animationTracks": [
              {"repeat": "yoyo", "steps": [{"durationSeconds": 0.52, "easeType": "sineinout", "animateProperties": {"alpha": 0.78}}]}
            ]
          }
        ]
      }
    }
  ]
}
```

## Stage backgrounds

A stage can have an animated background in the same format, a `background.json` in its folder with image paths and file refs written from the stage folder. See [the stage documentation](stages.md#backgroundjson).

## Example

This scene defines a spinning gear once, then in its canvas container draws the theme's background and places the gear twice, the second one bigger and spinning the other way:

```json
{
  "drawables": [
    {
      "id": "gear",
      "templateOnly": true,
      "filePath": "scenes/Gear0",
      "anchor": "center",
      "animationTracks": [
        {
          "repeat": "loop",
          "steps": [
            {
              "animateProperties": {"rotation": 6.28318},
              "durationSeconds": 20,
              "easeType": "linear"
            }
          ]
        }
      ]
    },
    {
      "id": "canvas",
      "size": {"width": 1280, "height": 720},
      "children": [
        {
          "filePath": "background/main"
        },
        {
          "ref": "gear",
          "overrides": {"position": {"x": 300, "y": 200}}
        },
        {
          "ref": "gear",
          "overrides": {
            "position": {"x": 600, "y": 200},
            "xScale": 1.5,
            "yScale": 1.5,
            "animationTracks": [{"steps": [{"animateProperties": {"rotation": -6.28318}}]}]
          }
        }
      ]
    }
  ]
}
```

For a full animation, see the [Panel Attack Modern title logo](../client/assets/themes/Panel%20Attack%20Modern/UIStyles/TitleLogo.json).

## Root Level Properties

### `drawables`
An array containing drawable objects that will be rendered. This is the main container for all visual elements in the scene.

## Drawable Properties

A drawable with a `type` draws what the type names, a shape or a sliced image, and one with a `filePath` and no `type` draws that image. One with neither is a container: it draws nothing itself and places its `children`.

A drawable can only have the properties it uses. Any other is an error when the file loads, naming the drawable and the property. The properties under Visual Properties are for a drawable that draws a shape or an image, so a container can't have an `alpha`: it would change nothing, as its children each draw in their own. A shape has a `color`, an image or a sliced image a `tint`, and the properties under Texture Properties are for an image.

### Basic Properties

#### `id`
A unique identifier for the drawable. Used for referencing this drawable from other drawables.

#### `filePath`
Path to an image file without its extension, relative to the theme folder for theme scenes. `@2x` and `@3x` versions are picked like for other theme images. When specified, loads a texture for this drawable that will be drawn.

#### `type`
Makes the drawable a shape or a sliced image instead of an image or a container. Either is drawn over its `size`, and takes the same position, transform, blending and animation properties as an image. A shape is drawn in its `color` and `alpha` and can't have a `filePath`; a sliced image draws the image of its `filePath`, in its `tint` and `alpha`. A type is written exactly as here, with its capital letters.
- `"Rectangle"`: a filled rectangle, or its outline with `lineWidth`
- `"Circle"`: a filled ellipse touching the four sides of its `size`, a circle when width and height are equal
- `"SlicedImage"`: the image of its `filePath` stretched over its `size` with its corners kept at their own size, see `slice`
- `"DashedRectangle"`: the outline of a rectangle in dashes, see `dashLength`

A shape or sliced image with no `size` fills its parent, so its parent must have a size. It keeps following the parent's size if that changes. A `size` on one needs both `width` and `height`.

```json
{
  "id": "Panel",
  "size": {"width": 200, "height": 40},
  "children": [
    {"type": "Rectangle", "color": [0.6, 0.6, 1], "alpha": 0.65},
    {"type": "Rectangle", "lineWidth": 1, "cornerRadius": 4},
    {"type": "Circle", "size": {"width": 8, "height": 8}, "position": {"x": 6, "y": 16}}
  ]
}
```

#### `lineWidth`
Only on a `"Rectangle"` or a `"DashedRectangle"`. When given, a rectangle is drawn as an outline of this width, centered on the edges of its size, instead of filled. A dashed rectangle needs one: the width of its dashes, centered alike.

#### `cornerRadius`
Only on a `"Rectangle"` or a `"DashedRectangle"`. Rounds its corners by this radius (default: square corners). Every box of the default theme that isn't a button is rounded by 8, less its `inset`, so the corners of one drawn inside another's edge stay parallel to it.

#### `dashLength` and `gapLength`
Only on a `"DashedRectangle"`, which needs both, and a `lineWidth` for the width of its dashes. How long each dash is along the outline, and the gap after it. The dashes start where the top edge leaves the top left corner and run clockwise, bending around rounded corners, and both lengths are stretched a little so a whole number of dashes shares the outline evenly.

```json
{"type": "DashedRectangle", "lineWidth": 2, "cornerRadius": 13, "inset": 1, "dashLength": 5, "gapLength": 4}
```

#### `slice`
Only on a `"SlicedImage"`, which needs one: `[left, top, right, bottom]`, how far the image's corners reach in from each of its sides. The distances are in the image's pixels at 1x, so half the pixels of an `@2x` file. Left and right together, or top and bottom, more than the image is wide or tall make its corners overlap.

The image is cut into nine pieces along those four lines. Its corners are drawn at their own size, its top and bottom edges stretch across, its left and right edges stretch down, and its middle fills the rest, so a frame or a rounded plate keeps its corners whatever size it is drawn over. Over a size too small for its corners, they shrink together. A sliced image stretches over its size, so it can't have a `wrap`.

```json
{
  "id": "Panel",
  "size": {"width": 200, "height": 40},
  "children": [
    {"type": "SlicedImage", "filePath": "scenes/plate", "slice": [16, 16, 16, 16]}
  ]
}
```

#### `ref`
Reference to another drawable by ID or to another JSON file. To reference an ID in this file, just use the ID. To reference an ID in another file use "scenes/file.json#id". If you want to import a whole file, you can just use "scenes/file.json". This allows reusing existing drawables or importing from external files. File references are relative to the theme folder like `filePath`, whichever file they are written in, so a reference can be copied between files unchanged. They can't contain `..`. Every import is its own copy, so a file can be imported more than once.

A reference may only have `id`, `ref`, `overrides` and `templateOnly`, anything else should go in `overrides`.

#### `templateOnly`
When true, the drawable isn't drawn itself and only exists to be referenced. Use it to define a part once and place copies of it with `ref` and `overrides`.

#### `overrides`
Table of property overrides to apply when using a `ref`. Allows customizing referenced drawables without modifying the original. This will directly apply the properties recursively, so you can apply deep overrides if you use the same structure. Arrays are overridden by position, so `"children": [{}, {}, {"tint": [1, 0, 0]}]` only tints the third child. Note you cannot apply overrides to a whole file import.

### Position and Size

#### `position`
Object containing `x` and `y` coordinates for the drawable's position, measured from its parent's top left unless it has a `parentAnchor`.
- `x`: Horizontal position (default: 0)
- `y`: Vertical position (default: 0)

#### `parentAnchor`
`[x, y]`: the point of the parent's size the `position` is measured from, as fractions of the parent's width and height (default: `[0, 0]`, the parent's top left). `[1, 0.5]` is the middle of the parent's right side and `[0.5, 1]` the middle of its bottom. The parent must have a size, and the drawable keeps following it if that changes. `anchor` still picks which point of the drawable itself is put there, and tracks animating `x` and `y` move it from that point.

```json
{
  "id": "Panel",
  "size": {"width": 200, "height": 40},
  "children": [
    {"filePath": "scenes/gear", "parentAnchor": [1, 0.5], "anchor": "center"},
    {"filePath": "scenes/badge", "parentAnchor": [1, 1], "anchor": "bottomRight", "position": {"x": -4, "y": -4}}
  ]
}
```

The gear is centered on the middle of the panel's right side, and the badge's bottom right is 4 in from the panel's bottom right.

#### `inset`
Only on a shape or sliced image with no `size`, which fills its parent (see `type`): how far inside each of the parent's sides it stays (default: 0). A negative inset puts it that far outside them, for a frame or a glow around the parent.

#### `size`
Object containing dimensions for the drawable. Use this to automatically change the xScale or yScale to be appropriate to match the given width or height, or for a repeated texture the area it tiles over, see `wrap`. For a shape or a sliced image it is the area it is drawn over, see `type`
- `width`: Width the drawable should be drawn
- `height`: Height the drawable should be drawn

### Transform Properties

#### `rotation`
Rotation angle in radians (default: 0).

#### `scale`
- `xScale`: how much to scale the image and children in x direction, you can't specify this and width
- `yScale`: how much to scale the image and children in y direction, you can't specify this and height

#### `anchor`
Determines which point of the drawable is positioned at the x,y coordinates. Options:
- `"topLeft"` (default)
- `"topCenter"`
- `"topRight"`
- `"centerLeft"`
- `"center"`
- `"centerRight"`
- `"bottomLeft"`
- `"bottomCenter"`
- `"bottomRight"`

Drawables with non-`"topLeft"` anchor must have width and height greater than 0 set or a texture

#### `pivot`
Determines the point around which rotation and scaling occur. Same options as `anchor` (default: `"center"` for drawables with a texture or a `type`, `"topLeft"` for containers).

Drawables with non-`"topLeft"` pivot must have width and height greater than 0 set or a texture

### Visual Properties

#### `alpha`
Transparency level from 0 (fully transparent) to 1 (fully opaque) (default: 1).

#### `tint`
Only on a drawable with an image. RGB color tint applied to the image as an array of three values [r, g, b] where each component ranges from 0 to 1 (default: [1, 1, 1] for white/no tint).

#### `color`
Only on a shape. The color the shape is drawn in, as an array of three values [r, g, b] where each component ranges from 0 to 1 (default: [1, 1, 1] for white). How opaque the shape is goes in `alpha`.

#### `blendMode`
How this drawable blends with what's behind it (default: `"alpha"`). Uses Love2D blend modes.

#### `alphaMode`
How alpha blending is calculated (default: `"alphamultiply"`). Uses Love2D alpha modes.

#### `stencil`
Boolean indicating whether this drawable should only draw in the spots all its previous siblings draw. I.E. the siblings before this drawable will mask it. (default: false).

### Texture Properties

#### `wrap`
When set to `"repeat"`, enables texture wrapping and adds scrolling capabilities. Sets up the texture to repeat and enables `scrollX`/`scrollY` properties. A repeated texture tiles over its `size` at its own size instead of stretching to it, so a small texture can cover the whole screen.

#### `scrollX`
Horizontal scroll offset for repeating textures (only available when `wrap` is `"repeat"`). It's drawn at whole pixels, so the texture's edges stay sharp while it scrolls.

#### `scrollY`
Vertical scroll offset for repeating textures (only available when `wrap` is `"repeat"`), drawn at whole pixels like `scrollX`.

### Animation Properties

#### `animationTracks`
Array of animation track objects that define how the drawable's properties change over time. Each track contains:

##### Track Properties:
- `steps`: Array of animation steps
- `repeat`: What the track does after its last step (default: `"none"`)
  - `"none"` – Stops at the end of the last step.
  - `"loop"` – Starts over from the first step.
  - `"yoyo"` – Plays the steps backwards back to the start, then forwards again, and so on.

##### Step Properties (within each step in `steps`):
- `durationSeconds`: How long this step takes to complete (required)
- `delaySeconds`: Delay before starting this step (optional)
- `easeType`: Easing function to use for the animation (required)
  - `linear` – Constant speed.
  - `quadin` / `quadout` / `quadinout` – Ease using t² (slow > fast, fast > slow, or both).
  - `cubicin` / `cubicout` / `cubicinout` – Steeper cubic curve (t³).
  - `quartin` / `quartout` / `quartinout` – Even steeper quartic curve (t⁴).
  - `quintin` / `quintout` / `quintinout` – Sharpest power curve (t⁵).
  - `sinein` / `sineout` / `sineinout` – Smooth wave-like motion.
  - `expoin` / `expoout` / `expoinout` – Exponential acceleration/deceleration.
  - `circin` / `circout` / `circinout` – Circular motion effect.
  - `backin` / `backout` / `backinout` – Overshoots slightly before settling.
  - `elasticin` / `elasticout` / `elasticinout` – Springy, elastic motion.
- `animateProperties`: Object containing the target values for properties to animate to. Animating a property the drawable doesn't have is an error, such as `alpha` on a container or `scrollX` on an image that isn't repeated.

### Hierarchy

#### `children`
Array of child drawables that will be rendered relative to this drawable's transform. Child drawables inherit the parent's transformations.

#### `states`
Only on the top-level drawable of a UI style file (see "UI styles in a theme"): an object with an array of drawables per state name. The drawables of the state the element is in are drawn after `children`, the same way children are. On any other drawable `states` is an error.
