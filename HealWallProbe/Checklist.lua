-- HealWallProbe: the after-combat checklist. Each visual test gets Yes / No and an
-- optional note; an answer is saved the moment it is clicked.
local _, ns = ...

local ROW_HEIGHT, WIDTH = 26, 680
local frame
local rows = {}

local function AnswerText(test)
  local saved = ns.db.results[test.id]
  return saved and saved.result or "-"
end

local function Answer(row, result)
  local note = row.note:GetText()
  ns.Record(ns.db, row.test.id, result, { source = "checklist" }, time(), note ~= "" and note or nil)
  row.status:SetText(result)
  row.answer, row.savedNote = result, note
end

-- A note typed after answering is saved when the note box loses focus (Enter does that too)
local function SaveLateNote(row)
  if row.answer and row.note:GetText() ~= row.savedNote then Answer(row, row.answer) end
end

local function CreateRow(index)
  local row = CreateFrame("Frame", nil, frame)
  row:SetSize(WIDTH - 24, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -32 - (index - 1) * ROW_HEIGHT)

  row.question = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.question:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.question:SetWidth(360)
  row.question:SetJustifyH("LEFT")

  for _, result in ipairs({ "yes", "no" }) do
    local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(40, 20)
    button:SetText(result == "yes" and "Yes" or "No")
    button:SetPoint("LEFT", row, "LEFT", result == "yes" and 366 or 408, 0)
    button:SetScript("OnClick", function() Answer(row, result) end)
  end

  row.note = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
  row.note:SetSize(150, 20)
  row.note:SetPoint("LEFT", row, "LEFT", 458, 0)
  row.note:SetAutoFocus(false)
  row.note:SetScript("OnEnterPressed", row.note.ClearFocus)
  row.note:SetScript("OnEscapePressed", row.note.ClearFocus)
  row.note:HookScript("OnEditFocusLost", function() SaveLateNote(row) end)

  row.status = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  row.status:SetPoint("LEFT", row, "LEFT", 616, 0)
  return row
end

local function CreateChecklistFrame()
  frame = CreateFrame("Frame", "HealWallProbeChecklist", UIParent, "BackdropTemplate")
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
  })
  frame:SetBackdropColor(0, 0, 0, 0.9)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  tinsert(UISpecialFrames, frame:GetName())

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
  title:SetText("HealWallProbe: what did you see? Skip anything you didn't notice. Note (optional), no names.")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
end

-- Shows one row per test, with its saved answer and an empty note
function ns.ShowChecklist(tests)
  if not frame then CreateChecklistFrame() end
  for index, test in ipairs(tests) do
    local row = rows[index] or CreateRow(index)
    rows[index] = row
    row.test = test
    row.question:SetText(test.question)
    row.answer = nil
    row.note:SetText("")
    row.status:SetText(AnswerText(test))
    row:Show()
  end
  for index = #tests + 1, #rows do rows[index]:Hide() end
  frame:SetSize(WIDTH, 44 + #tests * ROW_HEIGHT)
  frame:Show()
end
