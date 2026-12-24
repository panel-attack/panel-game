-- all objects are initialized the same way
-- the class we initialize with is passed with ct
local newTable = function(ct, ...)
  local new = setmetatable({}, ct)
  new:initializeObject(nil, ...)
  return new
end

local classMetaTable = {__call = newTable}

-- A class itself rather than an object of it, called to make one
---@alias ClassTable table|function

---@param init function function called on new objects of the class after the metatables have been applied
---@param parent any? parent class that has its own constructor called before init
---@param typeName string? optional type name for the class, sets classTable.TYPE if provided
---@return table classTable table acting as metatable for the class and acting as the constructor; uses the parent as its metatable
local class = function(init, parent, typeName)
  local classTable = {}
  classTable.__index = classTable
  -- Lua does not look up __call through the __index chain, so every class table gets its own
  classTable.__call = newTable
  -- make parent functions accessible, even if they may be shadowed
  classTable.super = parent

  if typeName then
    classTable.TYPE = typeName
  end
  classTable.initializeObject = function(new, super, ...)
    if new.super then
      if not super then
        -- we want to call recursively in order
        -- if we only pass new, we'll get the same super every time
        -- so add super as the argument so it can actually bubble up the inheritance tree recursively
        new.super.initializeObject(new, new.super, ...)
      else
        -- a reference to a super class got passed in!
        -- so check if that super has its own super and initialize that first if so
        if super.super then
          super.super.initializeObject(new, super.super, ...)
        end
      end
    end

    -- the init is a closure so every part of the inheritance tree will still call its correct init
    -- after the classes above have run their init
    init(new, ...)
  end

  if parent then
    setmetatable(classTable, parent)
  else
    setmetatable(classTable, classMetaTable)
  end

  return classTable
end

return class