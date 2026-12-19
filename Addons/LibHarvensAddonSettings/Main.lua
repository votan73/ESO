if LibHarvensAddonSettings then
	error("Library loaded already. Please remove all LibHarvensAddonSettings in sub folders.")
end

LibHarvensAddonSettings = {}
LibHarvensAddonSettings.version = 20109
local LibHarvensAddonSettings = LibHarvensAddonSettings

-----
-- Control Types
-----
LibHarvensAddonSettings.ST_CHECKBOX = 1
LibHarvensAddonSettings.ST_SLIDER = 2
LibHarvensAddonSettings.ST_EDIT = 3
LibHarvensAddonSettings.ST_DROPDOWN = 4
LibHarvensAddonSettings.ST_COLOR = 5
LibHarvensAddonSettings.ST_BUTTON = 6
LibHarvensAddonSettings.ST_LABEL = 7
LibHarvensAddonSettings.ST_SECTION = 8
LibHarvensAddonSettings.ST_ICONPICKER = 9
LibHarvensAddonSettings.ST_ATLASICONPICKER = 10
-----

LibHarvensAddonSettings.addons = {}

local AddonSettings = ZO_Object:Subclass()
local AddonSettingsControl = ZO_Object:Subclass()

LibHarvensAddonSettings.AddonSettings = AddonSettings
LibHarvensAddonSettings.AddonSettingsControl = AddonSettingsControl

-----
-- AddonSettingsControl class - represents single option control
-----
function AddonSettingsControl:New(callbackManager, type)
	local object = ZO_Object.New(self)
	object.type = type
	object.callbackManager = callbackManager
	if object.callbackManager then
		object.callbackManager:RegisterCallback("ValueChanged", object.SettingValueChangedCallback, object)
	end
	return object
end

--A removed row stops hearing the panel's other rows, so the panel lets go of it.
function AddonSettingsControl:Unregister()
	if self.callbackManager then
		self.callbackManager:UnregisterCallback("ValueChanged", self.SettingValueChangedCallback, self)
	end
end

function AddonSettingsControl:IsDisabled()
	return (self.disable == true) or (type(self.disable) == "function" and self.disable())
end

function AddonSettingsControl:SettingValueChangedCallback(changedSetting)
	if self == changedSetting then
		return
	end

	if self.getFunction then
		self:SetValue(self.getFunction())
	end

	if self.type == LibHarvensAddonSettings.ST_LABEL or self.type == LibHarvensAddonSettings.ST_SECTION then
		return
	end

	self:SetEnabled(not self:IsDisabled())
end

function AddonSettingsControl:SetAnchor(lastControl)
	if ZO_IsConsoleOrGameCoreUI() then
		return
	end
	self.control:ClearAnchors()
	if lastControl == LibHarvensAddonSettings.container then
		self.control:SetAnchor(TOPLEFT, lastControl, TOPLEFT, 0, 8)
	else
		self.control:SetAnchor(TOPLEFT, lastControl, BOTTOMLEFT, 0, 8)
	end
end

function AddonSettingsControl:ValueChanged(...)
	if type(self.setFunction) == "function" then
		self.setFunction(...)
	elseif type(self.clickHandler) == "function" then
		self.clickHandler(...)
	end
	if self.callbackManager then
		self.callbackManager:FireCallbacks("ValueChanged", self)
	end
end

function AddonSettingsControl:GetValueOrCallback(arg)
	return type(arg) == "function" and arg(self) or arg
end

function AddonSettingsControl:GetString(strOrId)
	return type(strOrId) == "number" and GetString(strOrId) or strOrId
end

function AddonSettingsControl:SetValue(...)
	if not self.control or not self.control.SetValue then
		return
	end
	return self.control:SetValue(...)
end

function AddonSettingsControl:ResetToDefaults()
	if self.ignoreDefault then
		return
	end
	if self.type == LibHarvensAddonSettings.ST_DROPDOWN then
		self:SetValue(self.default)
		if self.control then
			local itemIndex = 1
			local items = self:GetValueOrCallback(self.items)
			for i = 1, #items do
				if self.items[i].name == self.default then
					itemIndex = i
					break
				end
			end
			local combobox = self.control:GetDropDown()
			self.setFunction(combobox, self.default, self.items[itemIndex])
		end
	elseif self.type == LibHarvensAddonSettings.ST_COLOR then
		self:SetValue(unpack(self.default))
		self.setFunction(unpack(self.default))
	elseif self.type == LibHarvensAddonSettings.ST_ICONPICKER then
		self:SetValue(self.default or 1)
		local items = self:GetValueOrCallback(self.items)
		local combobox = self.control and self.control:GetDropDown()
		self.setFunction(combobox, self.default, self.items[self.default])
	elseif self.type == LibHarvensAddonSettings.ST_ATLASICONPICKER then
		self:SetValue(self.default or 1)
		local combobox = self.control and self.control:GetDropDown()
		self.setFunction(combobox, self.default)
	elseif self.setFunction then
		self:SetValue(self.default)
		self.setFunction(self.default)
	end
end

function AddonSettingsControl:GetHeight()
	return self.control:GetHeight() + 8
end
-----

-----
-- AddonSettings class - represents addon settings panel
-----
function AddonSettings:New(name, options)
	local object = ZO_Object.New(self)
	if type(options) == "table" then
		object.allowDefaults = options.allowDefaults
		object.defaultsFunction = options.defaultsFunction
		if options.allowRefresh then
			object.callbackManager = ZO_CallbackObject:New()
		end
	end
	object.name = name
	object.selected = false
	object.mouseOver = false
	object.settings = {}
	return object
end

function AddonSettings:SetAnchor(prev)
	if prev then
		self.prev = prev
		prev.next = self
		self.control:SetAnchor(TOPLEFT, prev.control, BOTTOMLEFT, 0, 8)
	else
		self.control:SetAnchor(TOPLEFT)
	end
end

function AddonSettings:InsertSetting(params, index)
	--Append if invalid or empty index
	if index == nil or index < 1 then
		index = #self.settings + 1
	end

	local setting = AddonSettingsControl:New(self.callbackManager, params.type)
	table.insert(self.settings, index, setting)
	setting:SetupControl(params)

	return setting, index
end

function AddonSettings:RefreshAfterSettingsChange(playAnimation)
	--Put insertions into proper sections.
	self:SetupSections()

	--Force the settings page to update immediately if currently showing.
	if self.selected then
		self:CreateControls()
	end

	--Update the container height in pc mode
	if not ZO_IsConsoleOrGameCoreUI() and self.selected then
		LibHarvensAddonSettings.container.endHeight = self:GetOverallHeight() + 8
		--Conditionally show the animation. Useful for simulating submenus
		if not playAnimation then
			LibHarvensAddonSettings.openTimeline:PlayInstantlyToEnd()
		else
			LibHarvensAddonSettings.openTimeline:PlayFromStart()
		end
	end
end

function AddonSettings:AddSetting(params, index, playAnimation)
	--Prevent an attempt at cleaning up the new control before it gets created.
	self:CleanUpIfSelected()

	local setting, insertIndex = self:InsertSetting(params, index)
	self:RefreshAfterSettingsChange(playAnimation)

	return setting, insertIndex
end

function AddonSettings:AddSettings(params, index, playAnimation)
	--It should be possible to set for i = (index or 1), #params + index and let the indexes be
	--built into the returned table, but that might be less intuitive to iterate through.
	self:CleanUpIfSelected()

	local ret = {}
	local indexes = {}
	for i = 1, #params do
		ret[i], indexes[i] = self:InsertSetting(params[i], index)
		if index ~= nil and index > 0 then
			index = index + 1
		end --Increment the index to add them in-order, not reverse order.
	end

	if #params > 0 then
		self:RefreshAfterSettingsChange(playAnimation)
	end

	return ret, indexes
end

--Unregisters the removed settings and refreshes the list, if anything was removed.
local function UnregisterCallbacks(addonSettings, removedSettingsList, playAnimation)
	if #removedSettingsList > 0 then
		for i = 1, #removedSettingsList do
			removedSettingsList[i]:Unregister()
		end
		addonSettings:RefreshAfterSettingsChange(playAnimation)
	end
end

--removes up to count settings at index.
--always refreshes list to ensure proper cleanup.
function AddonSettings:RemoveSettings(index, count, playAnimation)
	--It is important to cleanup before removing from table or else we can get stuck with the controls forever.
	self:CleanUpIfSelected()
	local removedSettingsList = {}
	if not count then
		count = 1
	end
	for i = 1, count do
		if not self.settings[index] then
			break
		end
		table.insert(removedSettingsList, table.remove(self.settings, index))
	end

	UnregisterCallbacks(self, removedSettingsList, playAnimation)

	return removedSettingsList
end

--removes all settings
--always refreshes list to ensure proper cleanup.
function AddonSettings:RemoveAllSettings(playAnimation)
	self:CleanUpIfSelected()

	local removedSettingsList = {}
	while #self.settings > 0 do
		table.insert(removedSettingsList, table.remove(self.settings, 1))
	end

	UnregisterCallbacks(self, removedSettingsList, playAnimation)

	return removedSettingsList
end

--Find the index of the first setting made from these params.
--This uses shallow table comparisons, which feels very unoptimal.
--If a setting's index position is static, it would be better to use the return value of AddSetting(s)
function AddonSettings:GetIndexOf(setting, areParams)
	if areParams then
		local tempSetting = AddonSettingsControl:New(self.callbackManager, setting.type)
		tempSetting:SetupControl(setting)
		setting = tempSetting
	end

	local foundIndex = nil
	for index, existing in pairs(self.settings) do
		local isMatch = true
		for k, v in pairs(setting) do
			local t = type(v)
			if t ~= "table" and t ~= "userdata" and existing[k] ~= v then
				isMatch = false
				break
			end
		end
		if isMatch then
			foundIndex = index
			break
		end
	end

	if areParams then
		--The temporary setting registered itself on the callback manager in New().
		setting:Unregister()
	end
	return foundIndex
end

function AddonSettings:Select()
	if self.selected then
		return
	end
	local isConsoleUI = ZO_IsConsoleOrGameCoreUI()
	if not isConsoleUI then
		LibHarvensAddonSettings:DetachContainer()
	end
	CALLBACK_MANAGER:FireCallbacks("LibHarvensAddonSettings_AddonSelected", self.name, self)

	if not isConsoleUI then
		LibHarvensAddonSettings:AttachContainerToControl(self.control)
		if self.prev then
			self.control:ClearAnchors()
			self.control:SetAnchor(TOPLEFT, self.prev.control, BOTTOMLEFT, 0, 8)
		end
		if self.next then
			LibHarvensAddonSettings:AttachControlToContainer(self.next.control)
		end
	end

	self.selected = true
	self:UpdateHighlight()
end

function AddonSettings:UpdateHighlight()
	if ZO_IsConsoleOrGameCoreUI() then
		return
	end
	if self.selected then
		self.control:GetNamedChild("Label"):SetColor(ZO_SELECTED_TEXT:UnpackRGB())
	elseif self.mouseOver then
		self.control:GetNamedChild("Label"):SetColor(ZO_HIGHLIGHT_TEXT:UnpackRGB())
	else
		self.control:GetNamedChild("Label"):SetColor(ZO_NORMAL_TEXT:UnpackRGB())
	end
end

function AddonSettings:ResetToDefaults()
	if self.selected and self.allowDefaults then
		for i = 1, #self.settings do
			self.settings[i]:ResetToDefaults()
		end
		if type(self.defaultsFunction) == "function" then
			self.defaultsFunction()
		end
		self:UpdateControls()
	end
end

function AddonSettings:CleanUp()
	for i = 1, #self.settings do
		self.settings[i]:CleanUp()
	end
end

function AddonSettings:CleanUpIfSelected()
	if not self.selected then
		return
	end
	return self:CleanUp()
end

function AddonSettings:GetOverallHeight()
	local sum = 0
	for i = 1, #self.settings do
		sum = sum + self.settings[i]:GetHeight()
	end
	return sum
end

function AddonSettings:Clear()
	self.settings = {}
	self.selected = false
end
-----

-----
-- LibHarvensAddonSettings singleton
-----
local function RemoveColorMarkup(name)
	name = zo_strgsub(name, "|[Cc][%w][%w][%w][%w][%w][%w]", "")
	name = zo_strgsub(name, "|[Rr]", "")
	return name
end

function LibHarvensAddonSettings:AddAddon(name, options)
	name = RemoveColorMarkup(name)

	for i = 1, #self.addons do
		if self.addons[i].name == name then
			return self.addons[i]
		end
	end
	local addonSettings = AddonSettings:New(name, options)
	table.insert(self.addons, addonSettings)

	return addonSettings
end

function LibHarvensAddonSettings:DetachContainer()
	if ZO_IsConsoleOrGameCoreUI() then
		return
	end
	self.container:ClearAnchors()
	if self.container.attached then
		self.container.attached:ClearAnchors()
		self.container.attached = nil
	end
end

function LibHarvensAddonSettings:AttachControlToContainer(control)
	if ZO_IsConsoleOrGameCoreUI() then
		return
	end
	control:ClearAnchors()
	control:SetAnchor(TOPLEFT, self.container, BOTTOMLEFT, 0, 8)
	self.container.attached = control
end

function LibHarvensAddonSettings:AttachContainerToControl(control)
	if ZO_IsConsoleOrGameCoreUI() then
		return
	end
	self.container:ClearAnchors()
	self.container:SetParent(control)
	self.container:SetAnchor(TOPLEFT, control, BOTTOMLEFT, 0, 0)
	self.container:SetHidden(false)
	self.container:SetHeight(0)
	self.container.currentHeight = 0
end

function LibHarvensAddonSettings:Initialize()
	if self.initialized then
		return
	end

	self:CreateAddonSettingsPanel()
	self:CreateControlPools()
	self:CreateAddonList()

	self.initialized = true
end

if COLOR_PICKER_GAMEPAD then
	SecurePostHook(
		COLOR_PICKER_GAMEPAD, -- Posthook the colour picker to allow users to adjust alpha values in addon colour pickers
		"UpdateDirectionalInput",
		function(self, deltaS)
			local left = GetGamepadLeftTriggerMagnitude()
			local right = GetGamepadRightTriggerMagnitude()
			local currentAlpha = self.alphaSlider:GetValue()
			local net = right - left
			self.alphaSlider:SetValue(currentAlpha + net / 50)
		end
	)

	COLOR_PICKER_GAMEPAD.alphaLabel:SetFont("ZoFontGamepad22") -- Currently the alpha label uses a PC fontdef so it doesn't load on console.
	COLOR_PICKER_GAMEPAD.alphaSlider:SetAnchor(TOP, COLOR_PICKER_GAMEPAD.alphaSlider:GetParent():GetNamedChild("ColorSelect"), BOTTOM, 0, 80)
	COLOR_PICKER_GAMEPAD.alphaLabel:ClearAnchors()
	COLOR_PICKER_GAMEPAD.alphaLabel:SetAnchor(RIGHT, COLOR_PICKER_GAMEPAD.alphaSlider, LEFT, -10, 0)
end
