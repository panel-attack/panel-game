---@meta

-- What LÖVE's own boot and callback scripts set on love without the wiki documenting it, so the generated love.lua lacks it

---@class love
---@field handlers table<string, function> the function that handles each kind of event love.event.poll returns
---@field restart any the value the game last restarted itself with, nil after a first start
---@field rawGameArguments string[] the command line arguments LÖVE was started with
---@field parsedGameArguments string[] the command line arguments meant for the game, without LÖVE's own
---@field arg {parseGameArguments: fun(arguments: string[]): string[]}
