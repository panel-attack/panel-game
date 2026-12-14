local FileUtils = require("client.src.FileUtils")

-- the save.lua file contains the read/write functions

local save = {}

-- reads the .txt file of the given path and filename
function save.read_txt_file(path_and_filename)
  local s
  s = love.filesystem.read(path_and_filename)
  if not s then
    s = "Failed to read file " .. path_and_filename
  else
    s = s:gsub("\r\n?", "\n")
  end
  return s or "Failed to read file"
end

-- writes to the "user_id.txt" file of the directory of the connected ip
---@param userID string
---@param serverIP string
function save.write_user_id_file(userID, serverIP)
  FileUtils.write("servers/" .. serverIP, "user_id.txt", tostring(userID))
end

-- reads the "user_id.txt" file of the directory of the connected ip
function save.read_user_id_file(serverIP)
  local userID
  pcall(
    function()
      userID = love.filesystem.read("servers/" .. serverIP .. "/user_id.txt")
      userID = userID:match("^%s*(.-)%s*$")
    end
  )
  return userID
end

-- Returns the attack file's settings, or nothing and why for a file that isn't a JSON object of them, such as one a failed copy
-- left empty
---@param path string
---@return table? trainingConf
---@return string? problem
function save.readAttackFile(path)
  local trainingConf, failure, decodeError = FileUtils.readJsonFile(path)
  if failure == "decode" then
    return nil, "it isn't valid JSON: " .. tostring(decodeError)
  elseif trainingConf ~= nil and type(trainingConf) ~= "table" then
    return nil, "it isn't a JSON object"
  elseif trainingConf ~= nil and trainingConf.attackPatterns ~= nil and type(trainingConf.attackPatterns) ~= "table" then
    return nil, "its attackPatterns isn't a list"
  elseif trainingConf then
    if not trainingConf.name or type(trainingConf.name) ~= "string" then
      -- love.filesystem paths always use / whatever the OS
      trainingConf.name = FileUtils.getFileNameWithoutExtension(path:match("[^/]*$"))
    end
    return trainingConf
  end
end

-- Returns the attack files in the folder and its subfolders, leaving out the ones that can't be read
---@param path string
---@return table[] trainingConfs
---@return table<string, string> invalidFiles why each file left out can't be read, by its path
function save.readAttackFiles(path)
  local results = {}
  local invalidFiles = {}
  local lfs = love.filesystem
  local raw_dir_list = FileUtils.getFilteredDirectoryItems(path)
  for _, v in ipairs(raw_dir_list) do
    local current_path = path .. "/" .. v
    if lfs.getInfo(current_path) then
      if lfs.getInfo(current_path).type == "directory" then
        local subfolderConfs, subfolderInvalidFiles = save.readAttackFiles(current_path)
        for _, training_conf in ipairs(subfolderConfs) do
          results[#results+1] = training_conf
        end
        for invalidPath, problem in pairs(subfolderInvalidFiles) do
          invalidFiles[invalidPath] = problem
        end
      else
        local training_conf, problem = save.readAttackFile(current_path)
        if problem then
          invalidFiles[current_path] = problem
        elseif training_conf ~= nil and training_conf.attackPatterns and #training_conf.attackPatterns > 0 then
          results[#results+1] = training_conf
        end
      end
    end
  end

  return results, invalidFiles
end

return save