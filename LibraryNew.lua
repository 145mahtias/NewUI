local InputService = game:GetService('UserInputService');
local TextService = game:GetService('TextService');
local CoreGui = game:GetService('CoreGui');
local Teams = game:GetService('Teams');
local Players = game:GetService('Players');
local RunService = game:GetService('RunService')
local TweenService = game:GetService('TweenService');
local RenderStepped = RunService.RenderStepped;
local LocalPlayer = Players.LocalPlayer;
local Mouse = LocalPlayer:GetMouse();

local ProtectGui = protectgui or (syn and syn.protect_gui) or (function() end);
local HttpService = game:GetService('HttpService');

-- < ProggyClean >
-- Downloaded once into the workspace folder and reused after that. When the executor has no file functions or the
-- download fails, the library keeps Enum.Font.Code at the same size, so nothing breaks.
local FontFolder = 'LinoriaLibSettings/fonts';
local FontUrl = 'https://raw.githubusercontent.com/ocornut/imgui/master/misc/fonts/ProggyClean.ttf';
local FontSize = 12;

local function LoadProggyClean()
    if not (writefile and readfile and isfile and isfolder and makefolder and getcustomasset) then
        return nil, 'executor is missing file functions or getcustomasset';
    end;

    local Ok, Result = pcall(function()
        for _, Path in next, { 'LinoriaLibSettings', FontFolder } do
            if not isfolder(Path) then
                makefolder(Path);
            end;
        end;

        local TtfPath = FontFolder .. '/ProggyClean.ttf';
        local JsonPath = FontFolder .. '/ProggyClean.json';

        local Data = isfile(TtfPath) and readfile(TtfPath) or '';

        if #Data < 1000 then
            Data = game:HttpGet(FontUrl);
            assert(#Data > 1000, 'download returned ' .. #Data .. ' bytes');
            writefile(TtfPath, Data);
        end;

        -- the family file is rewritten every run because getcustomasset paths belong to the session
        writefile(JsonPath, HttpService:JSONEncode({
            name = 'ProggyClean';
            faces = { { name = 'Regular'; weight = 400; style = 'normal'; assetId = getcustomasset(TtfPath); } };
        }));

        return Font.new(getcustomasset(JsonPath));
    end);

    if Ok and typeof(Result) == 'Font' then
        return Result;
    end;

    return nil, tostring(Result);
end;

local ScreenGui = Instance.new('ScreenGui');
ProtectGui(ScreenGui);

ScreenGui.Name = 'LinoriaMain';
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
ScreenGui.ResetOnSpawn = false;
ScreenGui.Parent = CoreGui;

-- Notifications, watermark and the keybind list live in their own gui so they always draw above every window.
local HudGui = Instance.new('ScreenGui');
ProtectGui(HudGui);

HudGui.Name = 'LinoriaHud';
HudGui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
HudGui.ResetOnSpawn = false;
HudGui.DisplayOrder = 5000;
HudGui.Parent = CoreGui;

local Toggles = {};
local Options = {};

getgenv().Toggles = Toggles;
getgenv().Options = Options;

local Library = {
    Registry = {};
    RegistryMap = {};

    HudRegistry = {};

    FontColor = Color3.fromRGB(255, 255, 255);
    MainColor = Color3.fromRGB(28, 26, 36);
    BackgroundColor = Color3.fromRGB(21, 19, 27);
    AccentColor = Color3.fromRGB(183, 148, 246);
    OutlineColor = Color3.fromRGB(52, 48, 74);
    RiskColor = Color3.fromRGB(255, 50, 50), -- 'Dangerous' toggles
    CautionColor = Color3.fromRGB(255, 200, 45), -- 'Risky' toggles

    Black = Color3.new(0, 0, 0);
    Font = Enum.Font.Code,
    FontSize = FontSize;

    OpenedFrames = {};
    DependencyBoxes = {};

    Signals = {};
    ScreenGui = ScreenGui;
    HudGui = HudGui;

    -- Window manager state (see CreateFloatingWindow)
    FloatingWindows = {};
    Destroyables = {};
    UnloadCallbacks = {};
    MenuListeners = {};
    MenuOpen = false;
    FloatOpenCount = 0;
    TopOrder = 10;
};

do
    local Face, Reason = LoadProggyClean();
    Library.FontFace = Face;

    if not Face then
        warn('[LinoriaLib] ProggyClean unavailable (' .. tostring(Reason) .. '), using Enum.Font.Code.');
    end;
end;

local FastTween = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);

function Library:Tween(Inst, Properties, Info)
    if typeof(Inst) ~= 'Instance' then
        return;
    end;

    local Tween = TweenService:Create(Inst, Info or FastTween, Properties);
    Tween:Play();

    return Tween;
end;

-- Fades Root and everything under it by tweening each object's own transparency.
-- Objects named Glow (and their children) and Cover are skipped because they manage their own transparency.
-- When showing, every object is set transparent first, so call it in the same step Root becomes visible.
local FadeCache = setmetatable({}, { __mode = 'k' });

function Library:FadeGui(Root, Visible, Time, Style)
    if typeof(Root) ~= 'Instance' then
        return;
    end;

    Time = Time or 0.3;

    local Info = TweenInfo.new(Time, Style or Enum.EasingStyle.Quad, Enum.EasingDirection.InOut);
    local Objects = Root:GetDescendants();

    table.insert(Objects, 1, Root);

    for _, Desc in next, Objects do
        if Desc.Name == 'Glow' or Desc.Name == 'Cover' or (Desc.Parent and Desc.Parent.Name == 'Glow') then
            continue;
        end;

        local Properties;

        if Desc:IsA('ImageLabel') then
            Properties = { 'ImageTransparency', 'BackgroundTransparency' };
        elseif Desc:IsA('TextLabel') or Desc:IsA('TextBox') or Desc:IsA('TextButton') then
            Properties = { 'TextTransparency', 'BackgroundTransparency' };
        elseif Desc:IsA('Frame') or Desc:IsA('ScrollingFrame') then
            Properties = { 'BackgroundTransparency' };
        elseif Desc:IsA('UIStroke') then
            Properties = { 'Transparency' };
        end;

        if Properties then
            local Cache = FadeCache[Desc];

            if not Cache then
                Cache = {};
                FadeCache[Desc] = Cache;
            end;

            for _, Prop in next, Properties do
                if Cache[Prop] == nil then
                    Cache[Prop] = Desc[Prop];
                end;

                local Rest = Cache[Prop];

                if Rest < 1 then
                    if Visible then
                        Desc[Prop] = 1;
                    end;

                    TweenService:Create(Desc, Info, { [Prop] = Visible and Rest or 1 }):Play();
                end;
            end;
        end;
    end;

    return Time;
end;

-- Soft glow around Target: nested rings of thin strokes that fade outward, tinted with the accent color.
-- Settings: Size (px, default 12), Strength (0..1, default 0.55), Radius (Target corner radius in px).
-- Returns an object with :SetShown(State, Time).
function Library:CreateGlow(Target, Settings)
    Settings = Settings or {};

    local RingCount = 8;
    local Strength = Settings.Strength or 0.55;
    local Radius = Settings.Radius or 0;
    local Thickness = (Settings.Size or 12) / RingCount;

    local Glow = { Strokes = {}; Rest = {}; };

    for Idx = 1, RingCount do
        local Offset = (Idx - 1) * Thickness;

        local Ring = Library:Create('Frame', {
            Name = 'Glow';
            Active = false;
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(-Offset, -Offset);
            Size = UDim2.new(1, Offset * 2, 1, Offset * 2);
            ZIndex = 1;
            Parent = Target;
        });


        local Stroke = Library:Create('UIStroke', {
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
            Color = Library.AccentColor;
            LineJoinMode = Enum.LineJoinMode.Round;
            Thickness = Thickness;
            Transparency = 1 - Strength * (1 - (Idx - 0.5) / RingCount) ^ 2;
            Parent = Ring;
        });

        Library:AddToRegistry(Stroke, { Color = 'AccentColor'; });

        Glow.Strokes[Idx] = Stroke;
        Glow.Rest[Idx] = Stroke.Transparency;
    end;

    function Glow:SetShown(State, Time)
        for Idx, Stroke in next, Glow.Strokes do
            local Value = State and Glow.Rest[Idx] or 1;

            if Time and Time > 0 then
                if State then
                    Stroke.Transparency = 1;
                end;

                Library:Tween(Stroke, { Transparency = Value; }, TweenInfo.new(Time, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut));
            else
                Stroke.Transparency = Value;
            end;
        end;
    end;

    return Glow;
end;

local DropdownTween = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);
local DropdownOpenTween = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);
local DropdownCloseTween = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut);
local DepboxOpenTween = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);
local DepboxCloseTween = TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut);
local DepboxIndent = 14; -- px the contents of a dependency box are moved right so the web has room beside them

local RainbowStep = 0
local Hue = 0

table.insert(Library.Signals, RenderStepped:Connect(function(Delta)
    RainbowStep = RainbowStep + Delta

    if RainbowStep >= (1 / 60) then
        RainbowStep = 0

        Hue = Hue + (1 / 400);

        if Hue > 1 then
            Hue = 0;
        end;

        Library.CurrentRainbowHue = Hue;
        Library.CurrentRainbowColor = Color3.fromHSV(Hue, 0.8, 1);
    end
end))

local function GetPlayersString()
    local PlayerList = Players:GetPlayers();

    for i = 1, #PlayerList do
        PlayerList[i] = PlayerList[i].Name;
    end;

    table.sort(PlayerList, function(str1, str2) return str1 < str2 end);

    return PlayerList;
end;

local function GetTeamsString()
    local TeamList = Teams:GetTeams();

    for i = 1, #TeamList do
        TeamList[i] = TeamList[i].Name;
    end;

    table.sort(TeamList, function(str1, str2) return str1 < str2 end);
    
    return TeamList;
end;

function Library:SafeCallback(f, ...)
    if (not f) then
        return;
    end;

    if not Library.NotifyOnError then
        return f(...);
    end;

    local success, event = pcall(f, ...);

    if not success then
        local _, i = event:find(":%d+: ");

        if not i then
            return Library:Notify(event);
        end;

        return Library:Notify(event:sub(i + 1), 3);
    end;
end;

function Library:AttemptSave()
    if Library.SaveManager then
        Library.SaveManager:Save();
    end;
end;

function Library:Create(Class, Properties)
    local _Instance = Class;

    if type(Class) == 'string' then
        _Instance = Instance.new(Class);
    end;

    for Property, Value in next, Properties do
        _Instance[Property] = Value;
    end;

    -- every text object uses the library font at the library size unless it asked for a different font
    if _Instance:IsA('TextLabel') or _Instance:IsA('TextBox') or _Instance:IsA('TextButton') then
        local Requested = Properties.Font;

        if Requested == nil or Requested == Library.Font then
            if Library.FontFace then
                _Instance.FontFace = Library.FontFace;
            end;

            _Instance.TextSize = Library.FontSize;
        end;
    end;

    return _Instance;
end;

function Library:ApplyTextStroke(Inst)
    Inst.TextStrokeTransparency = 1;

    Library:Create('UIStroke', {
        Color = Color3.new(0, 0, 0);
        Thickness = 1;
        LineJoinMode = Enum.LineJoinMode.Miter;
        Parent = Inst;
    });
end;

function Library:CreateLabel(Properties, IsHud)
    local _Instance = Library:Create('TextLabel', {
        BackgroundTransparency = 1;
        Font = Library.Font;
        TextColor3 = Library.FontColor;
        TextSize = 16;
        TextStrokeTransparency = 0;
    });

    Library:ApplyTextStroke(_Instance);

    Library:AddToRegistry(_Instance, {
        TextColor3 = 'FontColor';
    }, IsHud);

    return Library:Create(_Instance, Properties);
end;

-- < Magnet snapping >
-- Draggable frames stick to the outline of the main window and of the floating windows.
-- Dragging the main window also carries every floating window docked to it (directly or through another one).
Library.SnapDistance = 14; -- how close (px) an edge has to get before it snaps
Library.SnapGap = 4;       -- space left between two snapped frames

local function RectOf(Frame)
    local Pos, Size = Frame.AbsolutePosition, Frame.AbsoluteSize;
    return { X = Pos.X; Y = Pos.Y; W = Size.X; H = Size.Y; };
end;

local function SnapTargets(Moving)
    local Targets = {};
    local Main = Library.MainHolder;

    if Main and Main ~= Moving and Main.Visible then
        table.insert(Targets, Main);
    end;

    for _, Window in next, Library.FloatingWindows or {} do
        if Window.Visible and Window.Outer and Window.Outer ~= Moving then
            table.insert(Targets, Window.Outer);
        end;
    end;

    return Targets;
end;

function Library:SnapPosition(Moving, X, Y, W, H)
    local Distance, Gap = Library.SnapDistance, Library.SnapGap;
    local BestX, BestY = Distance + 1, Distance + 1;
    local SnapX, SnapY = X, Y;

    local function TryX(Value)
        local Off = math.abs(Value - X);
        if Off < BestX then BestX, SnapX = Off, Value; end;
    end;

    local function TryY(Value)
        local Off = math.abs(Value - Y);
        if Off < BestY then BestY, SnapY = Off, Value; end;
    end;

    for _, Target in next, SnapTargets(Moving) do
        local T = RectOf(Target);
        local NearRows = Y < T.Y + T.H + Distance and Y + H > T.Y - Distance;
        local NearColumns = X < T.X + T.W + Distance and X + W > T.X - Distance;

        if NearRows then
            TryX(T.X - Gap - W);     -- sit on the left side
            TryX(T.X + T.W + Gap);   -- sit on the right side
            TryY(T.Y);               -- line up the tops
            TryY(T.Y + T.H - H);     -- line up the bottoms
        end;

        if NearColumns then
            TryY(T.Y - Gap - H);     -- sit above
            TryY(T.Y + T.H + Gap);   -- sit below
            TryX(T.X);               -- line up the left edges
            TryX(T.X + T.W - W);     -- line up the right edges
        end;
    end;

    return SnapX, SnapY;
end;

local function IsDocked(A, B)
    local Gap = Library.SnapGap;
    local OverlapX = A.X < B.X + B.W and A.X + A.W > B.X;
    local OverlapY = A.Y < B.Y + B.H and A.Y + A.H > B.Y;

    local Beside = math.abs(A.X - (B.X + B.W + Gap)) <= 1 or math.abs(B.X - (A.X + A.W + Gap)) <= 1;
    local Stacked = math.abs(A.Y - (B.Y + B.H + Gap)) <= 1 or math.abs(B.Y - (A.Y + A.H + Gap)) <= 1;

    return (Beside and OverlapY) or (Stacked and OverlapX);
end;

-- Every visible floating window chained to Root, with its offset from Root.
function Library:GetDocked(Root)
    local RootRect = RectOf(Root);
    local Pending = SnapTargets(Root);
    local Queue, Docked = { RootRect }, {};
    local Index = 1;

    while Queue[Index] do
        local Base = Queue[Index];
        Index = Index + 1;

        for I = #Pending, 1, -1 do
            local Rect = RectOf(Pending[I]);

            if IsDocked(Base, Rect) then
                table.insert(Queue, Rect);
                table.insert(Docked, { Frame = Pending[I]; X = Rect.X - RootRect.X; Y = Rect.Y - RootRect.Y; });
                table.remove(Pending, I);
            end;
        end;
    end;

    return Docked;
end;

local function PlaceAt(Frame, X, Y)
    local Size, Anchor = Frame.AbsoluteSize, Frame.AnchorPoint;
    Frame.Position = UDim2.fromOffset(X + Size.X * Anchor.X, Y + Size.Y * Anchor.Y);
end;

function Library:MakeDraggable(Instance, Cutoff)
    Instance.Active = true;

    Instance.InputBegan:Connect(function(Input)
        if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
            return;
        end;

        -- one drag at a time, so overlapping windows don't move together
        if Library.Dragging and InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
            return;
        end;

        local ObjPos = Vector2.new(
            Mouse.X - Instance.AbsolutePosition.X,
            Mouse.Y - Instance.AbsolutePosition.Y
        );

        if ObjPos.Y > (Cutoff or 40) then
            return;
        end;

        Library.Dragging = Instance;

        local Followers = (Instance == Library.MainHolder) and Library:GetDocked(Instance) or nil;
        local LastX, LastY = Mouse.X, Mouse.Y;

        while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and Instance.Parent do
            -- a plain click must not move or snap anything
            if Mouse.X ~= LastX or Mouse.Y ~= LastY then
                LastX, LastY = Mouse.X, Mouse.Y;

                local X, Y = Mouse.X - ObjPos.X, Mouse.Y - ObjPos.Y;

                if Followers then
                    PlaceAt(Instance, X, Y);

                    for _, Item in next, Followers do
                        if Item.Frame.Parent then
                            PlaceAt(Item.Frame, X + Item.X, Y + Item.Y);
                        end;
                    end;
                else
                    local Size = Instance.AbsoluteSize;
                    PlaceAt(Instance, Library:SnapPosition(Instance, X, Y, Size.X, Size.Y));
                end;
            end;

            RenderStepped:Wait();
        end;

        Library.Dragging = nil;
    end)
end;

-- Vertical shading for accent fills; UIGradient multiplies, so it follows the theme colour.
function Library:Shade(Frame)
    Library:Create('UIGradient', {
        Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(180, 180, 180));
        Rotation = 90;
        Parent = Frame;
    });
end;

-- Groupbox title strip: shaded band, accent title, hairline under it. Sharp edges only.
function Library:StyleHeader(BoxInner, Label)
    local Band = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderSizePixel = 0;
        Position = UDim2.fromOffset(0, 2);
        Size = UDim2.new(1, 0, 0, 17);
        ZIndex = 4;
        Parent = BoxInner;
    });

    Library:Shade(Band);
    Library:AddToRegistry(Band, { BackgroundColor3 = 'MainColor'; });

    local Line = Library:Create('Frame', {
        BackgroundColor3 = Library.OutlineColor;
        BorderSizePixel = 0;
        Position = UDim2.fromOffset(0, 19);
        Size = UDim2.new(1, 0, 0, 1);
        ZIndex = 4;
        Parent = BoxInner;
    });

    Library:AddToRegistry(Line, { BackgroundColor3 = 'OutlineColor'; });

    Label.Position = UDim2.fromOffset(5, 1);
    Label.TextColor3 = Library.AccentColor;
    Library.RegistryMap[Label].Properties.TextColor3 = 'AccentColor';
end;

function Library:AddToolTip(InfoStr, HoverInstance)
    local X, Y = Library:GetTextBounds(InfoStr, Library.Font, 14);
    local Tooltip = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor,
        BorderColor3 = Library.OutlineColor,

        Size = UDim2.fromOffset(X + 5, Y + 4),
        ZIndex = 100,
        Parent = Library:GetGui(HoverInstance),

        Visible = false,
    })

    local Label = Library:CreateLabel({
        Position = UDim2.fromOffset(3, 1),
        Size = UDim2.fromOffset(X, Y);
        TextSize = 14;
        Text = InfoStr,
        TextColor3 = Library.FontColor,
        TextXAlignment = Enum.TextXAlignment.Left;
        ZIndex = Tooltip.ZIndex + 1,

        Parent = Tooltip;
    });

    Library:AddToRegistry(Tooltip, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'OutlineColor';
    });

    Library:AddToRegistry(Label, {
        TextColor3 = 'FontColor',
    });

    local IsHovering = false

    HoverInstance.MouseEnter:Connect(function()
        if Library:MouseIsOverOpenedFrame() then
            return
        end

        IsHovering = true

        Tooltip.Position = UDim2.fromOffset(Mouse.X + 15, Mouse.Y + 12)
        Tooltip.Visible = true

        while IsHovering do
            RunService.Heartbeat:Wait()
            Tooltip.Position = UDim2.fromOffset(Mouse.X + 15, Mouse.Y + 12)
        end
    end)

    HoverInstance.MouseLeave:Connect(function()
        IsHovering = false
        Tooltip.Visible = false
    end)
end

function Library:OnHighlight(HighlightInstance, Instance, Properties, PropertiesDefault)
    local function Apply(Set)
        local Reg = Library.RegistryMap[Instance];
        local Tweened = {};

        for Property, ColorIdx in next, Set do
            local Value = Library[ColorIdx] or ColorIdx;

            if typeof(Value) == 'Color3' then
                Tweened[Property] = Value;
            else
                Instance[Property] = Value;
            end;

            if Reg and Reg.Properties[Property] then
                Reg.Properties[Property] = ColorIdx;
            end;
        end;

        if next(Tweened) then
            Library:Tween(Instance, Tweened);
        end;
    end;

    HighlightInstance.MouseEnter:Connect(function()
        Apply(Properties);
    end)

    HighlightInstance.MouseLeave:Connect(function()
        Apply(PropertiesDefault);
    end)
end;

function Library:MouseIsOverOpenedFrame()
    for Frame, _ in next, Library.OpenedFrames do
        local AbsPos, AbsSize = Frame.AbsolutePosition, Frame.AbsoluteSize;

        if Mouse.X >= AbsPos.X and Mouse.X <= AbsPos.X + AbsSize.X
            and Mouse.Y >= AbsPos.Y and Mouse.Y <= AbsPos.Y + AbsSize.Y then

            return true;
        end;
    end;
end;

function Library:IsMouseOverFrame(Frame)
    local AbsPos, AbsSize = Frame.AbsolutePosition, Frame.AbsoluteSize;

    if Mouse.X >= AbsPos.X and Mouse.X <= AbsPos.X + AbsSize.X
        and Mouse.Y >= AbsPos.Y and Mouse.Y <= AbsPos.Y + AbsSize.Y then

        return true;
    end;
end;

function Library:UpdateDependencyBoxes()
    for _, Depbox in next, Library.DependencyBoxes do
        Depbox:Update();
    end;
end;

function Library:MapValue(Value, MinA, MaxA, MinB, MaxB)
    return (1 - ((Value - MinA) / (MaxA - MinA))) * MinB + ((Value - MinA) / (MaxA - MinA)) * MaxB;
end;

Library.BoundsCache = {};

function Library:GetTextBounds(Text, Font, Size, Resolution)
    if Library.FontFace then
        local Width = Resolution and Resolution.X or 1920;

        if Width ~= Width or Width > 100000 then
            Width = 100000;
        end;

        local Key = tostring(Text) .. '|' .. tostring(math.floor(Width));
        local Cached = Library.BoundsCache[Key];

        if Cached then
            return Cached.X, Cached.Y;
        end;

        local Ok, Bounds = pcall(function()
            local Params = Instance.new('GetTextBoundsParams');
            Params.Text = tostring(Text);
            Params.Font = Library.FontFace;
            Params.Size = Library.FontSize;
            Params.Width = Width;

            return TextService:GetTextBoundsAsync(Params);
        end);

        if Ok and typeof(Bounds) == 'Vector2' then
            Library.BoundsCache[Key] = Bounds;
            return Bounds.X, Bounds.Y;
        end;
    end;

    local Bounds = TextService:GetTextSize(Text, Library.FontSize, Font, Resolution or Vector2.new(1920, 1080))
    return Bounds.X, Bounds.Y
end;

function Library:GetDarkerColor(Color)
    local H, S, V = Color3.toHSV(Color);
    return Color3.fromHSV(H, S, V / 1.5);
end;
Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor);

function Library:GetAccentSequence()
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, Library.AccentColor),
        ColorSequenceKeypoint.new(1, Library.AccentColorDark),
    });
end;

function Library:AddToRegistry(Instance, Properties, IsHud)
    local Idx = #Library.Registry + 1;
    local Data = {
        Instance = Instance;
        Properties = Properties;
        Idx = Idx;
    };

    table.insert(Library.Registry, Data);
    Library.RegistryMap[Instance] = Data;

    if IsHud then
        table.insert(Library.HudRegistry, Data);
    end;
end;

function Library:RemoveFromRegistry(Instance)
    local Data = Library.RegistryMap[Instance];

    if Data then
        for Idx = #Library.Registry, 1, -1 do
            if Library.Registry[Idx] == Data then
                table.remove(Library.Registry, Idx);
            end;
        end;

        for Idx = #Library.HudRegistry, 1, -1 do
            if Library.HudRegistry[Idx] == Data then
                table.remove(Library.HudRegistry, Idx);
            end;
        end;

        Library.RegistryMap[Instance] = nil;
    end;
end;

function Library:UpdateColorsUsingRegistry()
    -- TODO: Could have an 'active' list of objects
    -- where the active list only contains Visible objects.

    -- IMPL: Could setup .Changed events on the AddToRegistry function
    -- that listens for the 'Visible' propert being changed.
    -- Visible: true => Add to active list, and call UpdateColors function
    -- Visible: false => Remove from active list.

    -- The above would be especially efficient for a rainbow menu color or live color-changing.

    for Idx, Object in next, Library.Registry do
        for Property, ColorIdx in next, Object.Properties do
            if type(ColorIdx) == 'string' then
                Object.Instance[Property] = Library[ColorIdx];
            elseif type(ColorIdx) == 'function' then
                Object.Instance[Property] = ColorIdx()
            end
        end;
    end;
end;

function Library:GiveSignal(Signal)
    -- Only used for signals not attached to library instances, as those should be cleaned up on object destruction by Roblox
    table.insert(Library.Signals, Signal)
end

function Library:Unload()
    -- Unload all of the signals
    for Idx = #Library.Signals, 1, -1 do
        local Connection = table.remove(Library.Signals, Idx)
        Connection:Disconnect()
    end

     -- Call our unload callback, maybe to undo some hooks etc
    for _, Callback in next, Library.UnloadCallbacks do
        Library:SafeCallback(Callback)
    end
    table.clear(Library.UnloadCallbacks)

    for Idx = #Library.FloatingWindows, 1, -1 do
        local Floating = Library.FloatingWindows[Idx];

        if Floating then
            Floating:Destroy();
        end;
    end;

    for Idx = #Library.Destroyables, 1, -1 do
        local Item = table.remove(Library.Destroyables, Idx);
        pcall(function() Item:Destroy() end);
    end;

    Library.MenuOpen = false;
    Library.FloatOpenCount = 0;

    HudGui:Destroy()
    ScreenGui:Destroy()
end

function Library:OnUnload(Callback)
    table.insert(Library.UnloadCallbacks, Callback)
end

Library:GiveSignal(ScreenGui.DescendantRemoving:Connect(function(Instance)
    if Library.RegistryMap[Instance] then
        Library:RemoveFromRegistry(Instance);
    end;
end))

local BaseAddons = {};

do
    local Funcs = {};

    function Funcs:AddColorPicker(Idx, Info)
        local ToggleLabel = self.TextLabel;
        -- local Container = self.Container;

        assert(Info.Default, 'AddColorPicker: Missing default value.');

        local ColorPicker = {
            Value = Info.Default;
            Transparency = Info.Transparency or 0;
            Type = 'ColorPicker';
            Title = type(Info.Title) == 'string' and Info.Title or 'Color picker',
            Callback = Info.Callback or function(Color) end;
        };

        function ColorPicker:SetHSVFromRGB(Color)
            local H, S, V = Color3.toHSV(Color);

            ColorPicker.Hue = H;
            ColorPicker.Sat = S;
            ColorPicker.Vib = V;
        end;

        ColorPicker:SetHSVFromRGB(ColorPicker.Value);

        local DisplayFrame = Library:Create('Frame', {
            BackgroundColor3 = ColorPicker.Value;
            BorderColor3 = Library:GetDarkerColor(ColorPicker.Value);
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(0, 28, 0, 14);
            ZIndex = 6;
            Parent = ToggleLabel;
        });

        -- Transparency image taken from https://github.com/matas3535/SplixPrivateDrawingLibrary/blob/main/Library.lua cus i'm lazy
        local CheckerFrame = Library:Create('ImageLabel', {
            BorderSizePixel = 0;
            Size = UDim2.new(0, 27, 0, 13);
            ZIndex = 5;
            Image = 'http://www.roblox.com/asset/?id=12977615774';
            Visible = not not Info.Transparency;
            Parent = DisplayFrame;
        });

        -- 1/16/23
        -- Rewrote this to be placed inside the Library ScreenGui
        -- There was some issue which caused RelativeOffset to be way off
        -- Thus the color picker would never show

        local PickerFrameOuter = Library:Create('Frame', {
            Name = 'Color';
            BackgroundColor3 = Color3.new(1, 1, 1);
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.fromOffset(DisplayFrame.AbsolutePosition.X, DisplayFrame.AbsolutePosition.Y + 18),
            Size = UDim2.fromOffset(230, Info.Transparency and 271 or 253);
            Visible = false;
            ZIndex = 15;
            Parent = Library:GetGui(ToggleLabel),
        });

        DisplayFrame:GetPropertyChangedSignal('AbsolutePosition'):Connect(function()
            PickerFrameOuter.Position = UDim2.fromOffset(DisplayFrame.AbsolutePosition.X, DisplayFrame.AbsolutePosition.Y + 18);
        end)

        local PickerFrameInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 16;
            Parent = PickerFrameOuter;
        });

        local Highlight = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 0, 2);
            ZIndex = 17;
            Parent = PickerFrameInner;
        });

        local SatVibMapOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.new(0, 4, 0, 25);
            Size = UDim2.new(0, 200, 0, 200);
            ZIndex = 17;
            Parent = PickerFrameInner;
        });

        local SatVibMapInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 18;
            Parent = SatVibMapOuter;
        });

        local SatVibMap = Library:Create('ImageLabel', {
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 18;
            Image = 'rbxassetid://4155801252';
            Parent = SatVibMapInner;
        });

        local CursorOuter = Library:Create('ImageLabel', {
            AnchorPoint = Vector2.new(0.5, 0.5);
            Size = UDim2.new(0, 6, 0, 6);
            BackgroundTransparency = 1;
            Image = 'http://www.roblox.com/asset/?id=9619665977';
            ImageColor3 = Color3.new(0, 0, 0);
            ZIndex = 19;
            Parent = SatVibMap;
        });

        local CursorInner = Library:Create('ImageLabel', {
            Size = UDim2.new(0, CursorOuter.Size.X.Offset - 2, 0, CursorOuter.Size.Y.Offset - 2);
            Position = UDim2.new(0, 1, 0, 1);
            BackgroundTransparency = 1;
            Image = 'http://www.roblox.com/asset/?id=9619665977';
            ZIndex = 20;
            Parent = CursorOuter;
        })

        local HueSelectorOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.new(0, 208, 0, 25);
            Size = UDim2.new(0, 15, 0, 200);
            ZIndex = 17;
            Parent = PickerFrameInner;
        });

        local HueSelectorInner = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(1, 1, 1);
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 18;
            Parent = HueSelectorOuter;
        });

        local HueCursor = Library:Create('Frame', { 
            BackgroundColor3 = Color3.new(1, 1, 1);
            AnchorPoint = Vector2.new(0, 0.5);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(1, 0, 0, 1);
            ZIndex = 18;
            Parent = HueSelectorInner;
        });

        local HueBoxOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.fromOffset(4, 228),
            Size = UDim2.new(0.5, -6, 0, 20),
            ZIndex = 18,
            Parent = PickerFrameInner;
        });

        local HueBoxInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 18,
            Parent = HueBoxOuter;
        });

        Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
            });
            Rotation = 90;
            Parent = HueBoxInner;
        });

        local HueBox = Library:Create('TextBox', {
            BackgroundTransparency = 1;
            Position = UDim2.new(0, 5, 0, 0);
            Size = UDim2.new(1, -5, 1, 0);
            Font = Library.Font;
            PlaceholderColor3 = Color3.fromRGB(190, 190, 190);
            PlaceholderText = 'Hex color',
            Text = '#FFFFFF',
            TextColor3 = Library.FontColor;
            TextSize = 14;
            TextStrokeTransparency = 0;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 20,
            Parent = HueBoxInner;
        });

        Library:ApplyTextStroke(HueBox);

        local RgbBoxBase = Library:Create(HueBoxOuter:Clone(), {
            Position = UDim2.new(0.5, 2, 0, 228),
            Size = UDim2.new(0.5, -6, 0, 20),
            Parent = PickerFrameInner
        });

        local RgbBox = Library:Create(RgbBoxBase.Frame:FindFirstChild('TextBox'), {
            Text = '255, 255, 255',
            PlaceholderText = 'RGB color',
            TextColor3 = Library.FontColor
        });

        local TransparencyBoxOuter, TransparencyBoxInner, TransparencyCursor;
        
        if Info.Transparency then 
            TransparencyBoxOuter = Library:Create('Frame', {
                BorderColor3 = Color3.new(0, 0, 0);
                Position = UDim2.fromOffset(4, 251);
                Size = UDim2.new(1, -8, 0, 15);
                ZIndex = 19;
                Parent = PickerFrameInner;
            });

            TransparencyBoxInner = Library:Create('Frame', {
                BackgroundColor3 = ColorPicker.Value;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 19;
                Parent = TransparencyBoxOuter;
            });

            Library:AddToRegistry(TransparencyBoxInner, { BorderColor3 = 'OutlineColor' });

            Library:Create('ImageLabel', {
                BackgroundTransparency = 1;
                Size = UDim2.new(1, 0, 1, 0);
                Image = 'http://www.roblox.com/asset/?id=12978095818';
                ZIndex = 20;
                Parent = TransparencyBoxInner;
            });

            TransparencyCursor = Library:Create('Frame', { 
                BackgroundColor3 = Color3.new(1, 1, 1);
                AnchorPoint = Vector2.new(0.5, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(0, 1, 1, 0);
                ZIndex = 21;
                Parent = TransparencyBoxInner;
            });
        end;

        local DisplayLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 0, 14);
            Position = UDim2.fromOffset(5, 5);
            TextXAlignment = Enum.TextXAlignment.Left;
            TextSize = 14;
            Text = ColorPicker.Title,--Info.Default;
            TextWrapped = false;
            ZIndex = 16;
            Parent = PickerFrameInner;
        });


        local ContextMenu = {}
        do
            ContextMenu.Options = {}
            ContextMenu.Container = Library:Create('Frame', {
                BorderColor3 = Color3.new(),
                ZIndex = 14,

                Visible = false,
                Parent = Library:GetGui(ToggleLabel)
            })

            ContextMenu.Inner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.fromScale(1, 1);
                ZIndex = 15;
                Parent = ContextMenu.Container;
            });

            Library:Create('UIListLayout', {
                Name = 'Layout',
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = ContextMenu.Inner;
            });

            Library:Create('UIPadding', {
                Name = 'Padding',
                PaddingLeft = UDim.new(0, 4),
                Parent = ContextMenu.Inner,
            });

            local function updateMenuPosition()
                ContextMenu.Container.Position = UDim2.fromOffset(
                    (DisplayFrame.AbsolutePosition.X + DisplayFrame.AbsoluteSize.X) + 4,
                    DisplayFrame.AbsolutePosition.Y + 1
                )
            end

            local function updateMenuSize()
                local menuWidth = 60
                for i, label in next, ContextMenu.Inner:GetChildren() do
                    if label:IsA('TextLabel') then
                        menuWidth = math.max(menuWidth, label.TextBounds.X)
                    end
                end

                ContextMenu.Container.Size = UDim2.fromOffset(
                    menuWidth + 8,
                    ContextMenu.Inner.Layout.AbsoluteContentSize.Y + 4
                )
            end

            DisplayFrame:GetPropertyChangedSignal('AbsolutePosition'):Connect(updateMenuPosition)
            ContextMenu.Inner.Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(updateMenuSize)

            task.spawn(updateMenuPosition)
            task.spawn(updateMenuSize)

            Library:AddToRegistry(ContextMenu.Inner, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            function ContextMenu:Show()
                self.Container.Visible = true
            end

            function ContextMenu:Hide()
                self.Container.Visible = false
            end

            function ContextMenu:AddOption(Str, Callback)
                if type(Callback) ~= 'function' then
                    Callback = function() end
                end

                local Button = Library:CreateLabel({
                    Active = false;
                    Size = UDim2.new(1, 0, 0, 15);
                    TextSize = 13;
                    Text = Str;
                    ZIndex = 16;
                    Parent = self.Inner;
                    TextXAlignment = Enum.TextXAlignment.Left,
                });

                Library:OnHighlight(Button, Button, 
                    { TextColor3 = 'AccentColor' },
                    { TextColor3 = 'FontColor' }
                );

                Button.InputBegan:Connect(function(Input)
                    if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                        return
                    end

                    Callback()
                end)
            end

            ContextMenu:AddOption('Copy color', function()
                Library.ColorClipboard = ColorPicker.Value
                Library:Notify('Copied color!', 2)
            end)

            ContextMenu:AddOption('Paste color', function()
                if not Library.ColorClipboard then
                    return Library:Notify('You have not copied a color!', 2)
                end
                ColorPicker:SetValueRGB(Library.ColorClipboard)
            end)


            ContextMenu:AddOption('Copy HEX', function()
                pcall(setclipboard, ColorPicker.Value:ToHex())
                Library:Notify('Copied hex code to clipboard!', 2)
            end)

            ContextMenu:AddOption('Copy RGB', function()
                pcall(setclipboard, table.concat({ math.floor(ColorPicker.Value.R * 255), math.floor(ColorPicker.Value.G * 255), math.floor(ColorPicker.Value.B * 255) }, ', '))
                Library:Notify('Copied RGB values to clipboard!', 2)
            end)

        end

        Library:AddToRegistry(PickerFrameInner, { BackgroundColor3 = 'BackgroundColor'; BorderColor3 = 'OutlineColor'; });
        Library:AddToRegistry(Highlight, { BackgroundColor3 = 'AccentColor'; });
        Library:AddToRegistry(SatVibMapInner, { BackgroundColor3 = 'BackgroundColor'; BorderColor3 = 'OutlineColor'; });

        Library:AddToRegistry(HueBoxInner, { BackgroundColor3 = 'MainColor'; BorderColor3 = 'OutlineColor'; });
        Library:AddToRegistry(RgbBoxBase.Frame, { BackgroundColor3 = 'MainColor'; BorderColor3 = 'OutlineColor'; });
        Library:AddToRegistry(RgbBox, { TextColor3 = 'FontColor', });
        Library:AddToRegistry(HueBox, { TextColor3 = 'FontColor', });

        local SequenceTable = {};

        for Hue = 0, 1, 0.1 do
            table.insert(SequenceTable, ColorSequenceKeypoint.new(Hue, Color3.fromHSV(Hue, 1, 1)));
        end;

        local HueSelectorGradient = Library:Create('UIGradient', {
            Color = ColorSequence.new(SequenceTable);
            Rotation = 90;
            Parent = HueSelectorInner;
        });

        HueBox.FocusLost:Connect(function(enter)
            if enter then
                local success, result = pcall(Color3.fromHex, HueBox.Text)
                if success and typeof(result) == 'Color3' then
                    ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib = Color3.toHSV(result)
                end
            end

            ColorPicker:Display()
        end)

        RgbBox.FocusLost:Connect(function(enter)
            if enter then
                local r, g, b = RgbBox.Text:match('(%d+),%s*(%d+),%s*(%d+)')
                if r and g and b then
                    ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib = Color3.toHSV(Color3.fromRGB(r, g, b))
                end
            end

            ColorPicker:Display()
        end)

        function ColorPicker:Display()
            ColorPicker.Value = Color3.fromHSV(ColorPicker.Hue, ColorPicker.Sat, ColorPicker.Vib);
            SatVibMap.BackgroundColor3 = Color3.fromHSV(ColorPicker.Hue, 1, 1);

            Library:Create(DisplayFrame, {
                BackgroundColor3 = ColorPicker.Value;
                BackgroundTransparency = ColorPicker.Transparency;
                BorderColor3 = Library:GetDarkerColor(ColorPicker.Value);
            });

            if TransparencyBoxInner then
                TransparencyBoxInner.BackgroundColor3 = ColorPicker.Value;
                TransparencyCursor.Position = UDim2.new(1 - ColorPicker.Transparency, 0, 0, 0);
            end;

            CursorOuter.Position = UDim2.new(ColorPicker.Sat, 0, 1 - ColorPicker.Vib, 0);
            HueCursor.Position = UDim2.new(0, 0, ColorPicker.Hue, 0);

            HueBox.Text = '#' .. ColorPicker.Value:ToHex()
            RgbBox.Text = table.concat({ math.floor(ColorPicker.Value.R * 255), math.floor(ColorPicker.Value.G * 255), math.floor(ColorPicker.Value.B * 255) }, ', ')

            Library:SafeCallback(ColorPicker.Callback, ColorPicker.Value);
            Library:SafeCallback(ColorPicker.Changed, ColorPicker.Value);
        end;

        function ColorPicker:OnChanged(Func)
            ColorPicker.Changed = Func;
            Func(ColorPicker.Value)
        end;

        function ColorPicker:Show()
            for Frame, Val in next, Library.OpenedFrames do
                if Frame.Name == 'Color' then
                    Frame.Visible = false;
                    Library.OpenedFrames[Frame] = nil;
                end;
            end;

            PickerFrameOuter.Visible = true;
            Library.OpenedFrames[PickerFrameOuter] = true;
        end;

        function ColorPicker:Hide()
            PickerFrameOuter.Visible = false;
            Library.OpenedFrames[PickerFrameOuter] = nil;
        end;

        function ColorPicker:SetValue(HSV, Transparency)
            local Color = Color3.fromHSV(HSV[1], HSV[2], HSV[3]);

            ColorPicker.Transparency = Transparency or 0;
            ColorPicker:SetHSVFromRGB(Color);
            ColorPicker:Display();
        end;

        function ColorPicker:SetValueRGB(Color, Transparency)
            ColorPicker.Transparency = Transparency or 0;
            ColorPicker:SetHSVFromRGB(Color);
            ColorPicker:Display();
        end;

        SatVibMap.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                    local MinX = SatVibMap.AbsolutePosition.X;
                    local MaxX = MinX + SatVibMap.AbsoluteSize.X;
                    local MouseX = math.clamp(Mouse.X, MinX, MaxX);

                    local MinY = SatVibMap.AbsolutePosition.Y;
                    local MaxY = MinY + SatVibMap.AbsoluteSize.Y;
                    local MouseY = math.clamp(Mouse.Y, MinY, MaxY);

                    ColorPicker.Sat = (MouseX - MinX) / (MaxX - MinX);
                    ColorPicker.Vib = 1 - ((MouseY - MinY) / (MaxY - MinY));
                    ColorPicker:Display();

                    RenderStepped:Wait();
                end;

                Library:AttemptSave();
            end;
        end);

        HueSelectorInner.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                    local MinY = HueSelectorInner.AbsolutePosition.Y;
                    local MaxY = MinY + HueSelectorInner.AbsoluteSize.Y;
                    local MouseY = math.clamp(Mouse.Y, MinY, MaxY);

                    ColorPicker.Hue = ((MouseY - MinY) / (MaxY - MinY));
                    ColorPicker:Display();

                    RenderStepped:Wait();
                end;

                Library:AttemptSave();
            end;
        end);

        DisplayFrame.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                if PickerFrameOuter.Visible then
                    ColorPicker:Hide()
                else
                    ContextMenu:Hide()
                    ColorPicker:Show()
                end;
            elseif Input.UserInputType == Enum.UserInputType.MouseButton2 and not Library:MouseIsOverOpenedFrame() then
                ContextMenu:Show()
                ColorPicker:Hide()
            end
        end);

        if TransparencyBoxInner then
            TransparencyBoxInner.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                        local MinX = TransparencyBoxInner.AbsolutePosition.X;
                        local MaxX = MinX + TransparencyBoxInner.AbsoluteSize.X;
                        local MouseX = math.clamp(Mouse.X, MinX, MaxX);

                        ColorPicker.Transparency = 1 - ((MouseX - MinX) / (MaxX - MinX));

                        ColorPicker:Display();

                        RenderStepped:Wait();
                    end;

                    Library:AttemptSave();
                end;
            end);
        end;

        Library:GiveSignal(InputService.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                local AbsPos, AbsSize = PickerFrameOuter.AbsolutePosition, PickerFrameOuter.AbsoluteSize;

                if Mouse.X < AbsPos.X or Mouse.X > AbsPos.X + AbsSize.X
                    or Mouse.Y < (AbsPos.Y - 20 - 1) or Mouse.Y > AbsPos.Y + AbsSize.Y then

                    ColorPicker:Hide();
                end;

                if not Library:IsMouseOverFrame(ContextMenu.Container) then
                    ContextMenu:Hide()
                end
            end;

            if Input.UserInputType == Enum.UserInputType.MouseButton2 and ContextMenu.Container.Visible then
                if not Library:IsMouseOverFrame(ContextMenu.Container) and not Library:IsMouseOverFrame(DisplayFrame) then
                    ContextMenu:Hide()
                end
            end
        end))

        ColorPicker:Display();
        ColorPicker.DisplayFrame = DisplayFrame

        Options[Idx] = ColorPicker;

        return self;
    end;

    function Funcs:AddKeyPicker(Idx, Info)
        local ParentObj = self;
        local ToggleLabel = self.TextLabel;
        local Container = self.Container;

        assert(Info.Default, 'AddKeyPicker: Missing default value.');

        local KeyPicker = {
            Value = Info.Default;
            Toggled = false;
            Mode = Info.Mode or 'Toggle'; -- Always, Toggle, Hold
            Type = 'KeyPicker';
            Callback = Info.Callback or function(Value) end;
            ChangedCallback = Info.ChangedCallback or function(New) end;

            SyncToggleState = Info.SyncToggleState or false;
        };

        if KeyPicker.SyncToggleState then
            Info.Modes = { 'Toggle' }
            Info.Mode = 'Toggle'
        end

        local PickOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(0, 28, 0, 15);
            ZIndex = 6;
            Parent = ToggleLabel;
        });

        local PickInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 7;
            Parent = PickOuter;
        });

        Library:AddToRegistry(PickInner, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        });

        local DisplayLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 1, 0);
            TextSize = 13;
            Text = Info.Default;
            TextWrapped = true;
            ZIndex = 8;
            Parent = PickInner;
        });

        local ModeSelectOuter = Library:Create('Frame', {
            BorderColor3 = Color3.new(0, 0, 0);
            Position = UDim2.fromOffset(ToggleLabel.AbsolutePosition.X + ToggleLabel.AbsoluteSize.X + 4, ToggleLabel.AbsolutePosition.Y + 1);
            Size = UDim2.new(0, 60, 0, 45 + 2);
            Visible = false;
            ZIndex = 14;
            Parent = Library:GetGui(ToggleLabel);
        });

        ToggleLabel:GetPropertyChangedSignal('AbsolutePosition'):Connect(function()
            ModeSelectOuter.Position = UDim2.fromOffset(ToggleLabel.AbsolutePosition.X + ToggleLabel.AbsoluteSize.X + 4, ToggleLabel.AbsolutePosition.Y + 1);
        end);

        local ModeSelectInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 15;
            Parent = ModeSelectOuter;
        });

        Library:AddToRegistry(ModeSelectInner, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:Create('UIListLayout', {
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = ModeSelectInner;
        });

        -- One row in the keybind list: state bar, name, mode tag and a key badge.
        local RowText = tostring(Info.Text or ToggleLabel.Text);

        local Row = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Size = UDim2.new(1, 0, 0, 18);
            Visible = false;
            ZIndex = 110;
            Parent = Library.KeybindContainer;
        });

        local RowGlow = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 110;
            Parent = Row;
        });

        Library:Create('UIGradient', {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.78),
                NumberSequenceKeypoint.new(1, 1),
            });
            Parent = RowGlow;
        });

        Library:AddToRegistry(RowGlow, { BackgroundColor3 = 'AccentColor'; }, true);

        local RowBar = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0, 0.5);
            BackgroundColor3 = Library.OutlineColor;
            BorderSizePixel = 0;
            Position = UDim2.new(0, 6, 0.5, 0);
            Size = UDim2.fromOffset(2, 10);
            ZIndex = 112;
            Parent = Row;
        });

        Library:AddToRegistry(RowBar, { BackgroundColor3 = 'OutlineColor'; }, true);

        local RowName = Library:CreateLabel({
            Position = UDim2.fromOffset(14, 0);
            Size = UDim2.new(1, -20, 1, 0);
            Text = RowText;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 112;
            Parent = Row;
        }, true);

        local RowMode = Library:CreateLabel({
            AnchorPoint = Vector2.new(1, 0.5);
            Position = UDim2.new(1, -40, 0.5, 0);
            Size = UDim2.fromOffset(40, 14);
            TextTransparency = 0.45;
            TextXAlignment = Enum.TextXAlignment.Right;
            ZIndex = 112;
            Parent = Row;
        }, true);

        local BadgeOuter = Library:Create('Frame', {
            AnchorPoint = Vector2.new(1, 0.5);
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderSizePixel = 0;
            Position = UDim2.new(1, -6, 0.5, 0);
            Size = UDim2.fromOffset(24, 14);
            ZIndex = 111;
            Parent = Row;
        });

        local BadgeInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Position = UDim2.new(0, 1, 0, 1);
            Size = UDim2.new(1, -2, 1, -2);
            ZIndex = 112;
            Parent = BadgeOuter;
        });

        Library:AddToRegistry(BadgeInner, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        }, true);

        local BadgeLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 113;
            Parent = BadgeInner;
        }, true);

        local Modes = Info.Modes or { 'Always', 'Toggle', 'Hold' };
        local ModeButtons = {};

        for Idx, Mode in next, Modes do
            local ModeButton = {};

            local Label = Library:CreateLabel({
                Active = false;
                Size = UDim2.new(1, 0, 0, 15);
                TextSize = 13;
                Text = Mode;
                ZIndex = 16;
                Parent = ModeSelectInner;
            });

            function ModeButton:Select()
                for _, Button in next, ModeButtons do
                    Button:Deselect();
                end;

                KeyPicker.Mode = Mode;

                Label.TextColor3 = Library.AccentColor;
                Library.RegistryMap[Label].Properties.TextColor3 = 'AccentColor';

                ModeSelectOuter.Visible = false;
            end;

            function ModeButton:Deselect()
                KeyPicker.Mode = nil;

                Label.TextColor3 = Library.FontColor;
                Library.RegistryMap[Label].Properties.TextColor3 = 'FontColor';
            end;

            Label.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    ModeButton:Select();
                    Library:AttemptSave();
                end;
            end);

            if Mode == KeyPicker.Mode then
                ModeButton:Select();
            end;

            ModeButtons[Mode] = ModeButton;
        end;

        function KeyPicker:Update()
            if Info.NoUI then
                return;
            end;

            local State = KeyPicker:GetState();
            local KeyText = tostring(KeyPicker.Value);
            local ModeText = string.lower(tostring(KeyPicker.Mode));

            BadgeLabel.Text = KeyText;
            RowMode.Text = ModeText;

            local NameW = Library:GetTextBounds(RowText, Library.Font, Library.FontSize);
            local ModeW = Library:GetTextBounds(ModeText, Library.Font, Library.FontSize);
            local KeyW = Library:GetTextBounds(KeyText, Library.Font, Library.FontSize);
            local BadgeW = KeyW + 10;

            BadgeOuter.Size = UDim2.fromOffset(BadgeW, 14);
            RowMode.Position = UDim2.new(1, -(BadgeW + 12), 0.5, 0);
            RowMode.Size = UDim2.fromOffset(ModeW + 2, 14);

            Row:SetAttribute('MinWidth', 14 + NameW + 16 + ModeW + 6 + BadgeW + 6);
            Row:SetAttribute('Active', State);
            Row.Visible = true;

            -- colours tween between idle and active, the registry entries follow so a theme change keeps the state
            Library:Tween(RowName, { TextColor3 = State and Library.AccentColor or Library.FontColor; });
            Library:Tween(RowBar, { BackgroundColor3 = State and Library.AccentColor or Library.OutlineColor; });
            Library:Tween(BadgeInner, { BorderColor3 = State and Library.AccentColor or Library.OutlineColor; });
            Library:Tween(RowGlow, { BackgroundTransparency = State and 0 or 1; });

            Library.RegistryMap[RowName].Properties.TextColor3 = State and 'AccentColor' or 'FontColor';
            Library.RegistryMap[RowBar].Properties.BackgroundColor3 = State and 'AccentColor' or 'OutlineColor';
            Library.RegistryMap[BadgeInner].Properties.BorderColor3 = State and 'AccentColor' or 'OutlineColor';

            Library:UpdateKeybindList();
        end;

        function KeyPicker:GetState()
            if KeyPicker.Mode == 'Always' then
                return true;
            elseif KeyPicker.Mode == 'Hold' then
                if KeyPicker.Value == 'None' then
                    return false;
                end

                local Key = KeyPicker.Value;

                if Key == 'MB1' or Key == 'MB2' then
                    return Key == 'MB1' and InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                        or Key == 'MB2' and InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2);
                else
                    return InputService:IsKeyDown(Enum.KeyCode[KeyPicker.Value]);
                end;
            else
                return KeyPicker.Toggled;
            end;
        end;

        function KeyPicker:SetValue(Data)
            local Key, Mode = Data[1], Data[2];
            DisplayLabel.Text = Key;
            KeyPicker.Value = Key;
            ModeButtons[Mode]:Select();
            KeyPicker:Update();
        end;

        function KeyPicker:OnClick(Callback)
            KeyPicker.Clicked = Callback
        end

        function KeyPicker:OnChanged(Callback)
            KeyPicker.Changed = Callback
            Callback(KeyPicker.Value)
        end

        if ParentObj.Addons then
            table.insert(ParentObj.Addons, KeyPicker)
        end

        function KeyPicker:DoClick()
            if ParentObj.Type == 'Toggle' and KeyPicker.SyncToggleState then
                ParentObj:SetValue(not ParentObj.Value)
            end

            Library:SafeCallback(KeyPicker.Callback, KeyPicker.Toggled)
            Library:SafeCallback(KeyPicker.Clicked, KeyPicker.Toggled)
        end

        local Picking = false;

        PickOuter.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                Picking = true;

                DisplayLabel.Text = '';

                local Break;
                local Text = '';

                task.spawn(function()
                    while (not Break) do
                        if Text == '...' then
                            Text = '';
                        end;

                        Text = Text .. '.';
                        DisplayLabel.Text = Text;

                        wait(0.4);
                    end;
                end);

                wait(0.2);

                local Event;
                Event = InputService.InputBegan:Connect(function(Input)
                    local Key;

                    if Input.UserInputType == Enum.UserInputType.Keyboard then
                        Key = Input.KeyCode.Name;
                    elseif Input.UserInputType == Enum.UserInputType.MouseButton1 then
                        Key = 'MB1';
                    elseif Input.UserInputType == Enum.UserInputType.MouseButton2 then
                        Key = 'MB2';
                    end;

                    Break = true;
                    Picking = false;

                    DisplayLabel.Text = Key;
                    KeyPicker.Value = Key;

                    Library:SafeCallback(KeyPicker.ChangedCallback, Input.KeyCode or Input.UserInputType)
                    Library:SafeCallback(KeyPicker.Changed, Input.KeyCode or Input.UserInputType)

                    Library:AttemptSave();

                    Event:Disconnect();
                end);
            elseif Input.UserInputType == Enum.UserInputType.MouseButton2 and not Library:MouseIsOverOpenedFrame() then
                ModeSelectOuter.Visible = true;
            end;
        end);

        Library:GiveSignal(InputService.InputBegan:Connect(function(Input)
            if (not Picking) then
                if KeyPicker.Mode == 'Toggle' then
                    local Key = KeyPicker.Value;

                    if Key == 'MB1' or Key == 'MB2' then
                        if Key == 'MB1' and Input.UserInputType == Enum.UserInputType.MouseButton1
                        or Key == 'MB2' and Input.UserInputType == Enum.UserInputType.MouseButton2 then
                            KeyPicker.Toggled = not KeyPicker.Toggled
                            KeyPicker:DoClick()
                        end;
                    elseif Input.UserInputType == Enum.UserInputType.Keyboard then
                        if Input.KeyCode.Name == Key then
                            KeyPicker.Toggled = not KeyPicker.Toggled;
                            KeyPicker:DoClick()
                        end;
                    end;
                end;

                KeyPicker:Update();
            end;

            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                local AbsPos, AbsSize = ModeSelectOuter.AbsolutePosition, ModeSelectOuter.AbsoluteSize;

                if Mouse.X < AbsPos.X or Mouse.X > AbsPos.X + AbsSize.X
                    or Mouse.Y < (AbsPos.Y - 20 - 1) or Mouse.Y > AbsPos.Y + AbsSize.Y then

                    ModeSelectOuter.Visible = false;
                end;
            end;
        end))

        Library:GiveSignal(InputService.InputEnded:Connect(function(Input)
            if (not Picking) then
                KeyPicker:Update();
            end;
        end))

        KeyPicker:Update();

        Options[Idx] = KeyPicker;

        return self;
    end;

    BaseAddons.__index = Funcs;
    BaseAddons.__namecall = function(Table, Key, ...)
        return Funcs[Key](...);
    end;
end;

local BaseGroupbox = {};

do
    local Funcs = {};

    function Funcs:AddBlank(Size)
        local Groupbox = self;
        local Container = Groupbox.Container;

        Library:Create('Frame', {
            BackgroundTransparency = 1;
            Size = UDim2.new(1, 0, 0, Size);
            ZIndex = 1;
            Parent = Container;
        });
    end;

    function Funcs:AddLabel(Text, DoesWrap)
        local Label = {};

        local Groupbox = self;
        local Container = Groupbox.Container;

        local TextLabel = Library:CreateLabel({
            Size = UDim2.new(1, -4, 0, 15);
            TextSize = 14;
            Text = Text;
            TextWrapped = DoesWrap or false,
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 5;
            Parent = Container;
        });

        if DoesWrap then
            local Y = select(2, Library:GetTextBounds(Text, Library.Font, 14, Vector2.new(TextLabel.AbsoluteSize.X, math.huge)))
            TextLabel.Size = UDim2.new(1, -4, 0, Y)
        else
            Library:Create('UIListLayout', {
                Padding = UDim.new(0, 4);
                FillDirection = Enum.FillDirection.Horizontal;
                HorizontalAlignment = Enum.HorizontalAlignment.Right;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = TextLabel;
            });
        end

        Label.TextLabel = TextLabel;
        Label.Container = Container;

        function Label:SetText(Text)
            TextLabel.Text = Text

            if DoesWrap then
                local Y = select(2, Library:GetTextBounds(Text, Library.Font, 14, Vector2.new(TextLabel.AbsoluteSize.X, math.huge)))
                TextLabel.Size = UDim2.new(1, -4, 0, Y)
            end

            Groupbox:Resize();
        end

        if (not DoesWrap) then
            setmetatable(Label, BaseAddons);
        end

        Groupbox:AddBlank(5);
        Groupbox:Resize();

        return Label;
    end;

    function Funcs:AddButton(...)
        -- TODO: Eventually redo this
        local Button = {};
        local function ProcessButtonParams(Class, Obj, ...)
            local Props = select(1, ...)
            if type(Props) == 'table' then
                Obj.Text = Props.Text
                Obj.Func = Props.Func
                Obj.DoubleClick = Props.DoubleClick
                Obj.Tooltip = Props.Tooltip
            else
                Obj.Text = select(1, ...)
                Obj.Func = select(2, ...)
            end

            assert(type(Obj.Func) == 'function', 'AddButton: `Func` callback is missing.');
        end

        ProcessButtonParams('Button', Button, ...)

        local Groupbox = self;
        local Container = Groupbox.Container;

        local function CreateBaseButton(Button)
            local Outer = Library:Create('Frame', {
                BackgroundColor3 = Color3.new(0, 0, 0);
                BorderColor3 = Color3.new(0, 0, 0);
                Size = UDim2.new(1, -4, 0, 20);
                ZIndex = 5;
            });

            local Inner = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 1, 0);
                ZIndex = 6;
                Parent = Outer;
            });

            local Label = Library:CreateLabel({
                Size = UDim2.new(1, 0, 1, 0);
                TextSize = 14;
                Text = Button.Text;
                ZIndex = 6;
                Parent = Inner;
            });

            Library:Create('UIGradient', {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
                });
                Rotation = 90;
                Parent = Inner;
            });

            Library:AddToRegistry(Outer, {
                BorderColor3 = 'Black';
            });

            Library:AddToRegistry(Inner, {
                BackgroundColor3 = 'MainColor';
                BorderColor3 = 'OutlineColor';
            });

            Library:OnHighlight(Outer, Outer,
                { BorderColor3 = 'AccentColor' },
                { BorderColor3 = 'Black' }
            );

            return Outer, Inner, Label
        end

        local function InitEvents(Button)
            local function WaitForEvent(event, timeout, validator)
                local bindable = Instance.new('BindableEvent')
                local connection = event:Once(function(...)

                    if type(validator) == 'function' and validator(...) then
                        bindable:Fire(true)
                    else
                        bindable:Fire(false)
                    end
                end)
                task.delay(timeout, function()
                    connection:disconnect()
                    bindable:Fire(false)
                end)
                return bindable.Event:Wait()
            end

            local function ValidateClick(Input)
                if Library:MouseIsOverOpenedFrame() then
                    return false
                end

                if Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                    return false
                end

                return true
            end

            Button.Outer.InputBegan:Connect(function(Input)
                if not ValidateClick(Input) then return end
                if Button.Locked then return end

                if Button.DoubleClick then
                    Library:RemoveFromRegistry(Button.Label)
                    Library:AddToRegistry(Button.Label, { TextColor3 = 'AccentColor' })

                    Button.Label.TextColor3 = Library.AccentColor
                    Button.Label.Text = 'Are you sure?'
                    Button.Locked = true

                    local clicked = WaitForEvent(Button.Outer.InputBegan, 0.5, ValidateClick)

                    Library:RemoveFromRegistry(Button.Label)
                    Library:AddToRegistry(Button.Label, { TextColor3 = 'FontColor' })

                    Button.Label.TextColor3 = Library.FontColor
                    Button.Label.Text = Button.Text
                    task.defer(rawset, Button, 'Locked', false)

                    if clicked then
                        Library:SafeCallback(Button.Func)
                    end

                    return
                end

                Library:SafeCallback(Button.Func);
            end)
        end

        Button.Outer, Button.Inner, Button.Label = CreateBaseButton(Button)
        Button.Outer.Parent = Container

        InitEvents(Button)

        function Button:AddTooltip(tooltip)
            if type(tooltip) == 'string' then
                Library:AddToolTip(tooltip, self.Outer)
            end
            return self
        end


        function Button:AddButton(...)
            local SubButton = {}

            ProcessButtonParams('SubButton', SubButton, ...)

            self.Outer.Size = UDim2.new(0.5, -2, 0, 20)

            SubButton.Outer, SubButton.Inner, SubButton.Label = CreateBaseButton(SubButton)

            SubButton.Outer.Position = UDim2.new(1, 3, 0, 0)
            SubButton.Outer.Size = UDim2.fromOffset(self.Outer.AbsoluteSize.X - 2, self.Outer.AbsoluteSize.Y)
            SubButton.Outer.Parent = self.Outer

            function SubButton:AddTooltip(tooltip)
                if type(tooltip) == 'string' then
                    Library:AddToolTip(tooltip, self.Outer)
                end
                return SubButton
            end

            if type(SubButton.Tooltip) == 'string' then
                SubButton:AddTooltip(SubButton.Tooltip)
            end

            InitEvents(SubButton)
            return SubButton
        end

        if type(Button.Tooltip) == 'string' then
            Button:AddTooltip(Button.Tooltip)
        end

        Groupbox:AddBlank(5);
        Groupbox:Resize();

        return Button;
    end;

    function Funcs:AddDivider()
        local Groupbox = self;
        local Container = self.Container

        local Divider = {
            Type = 'Divider',
        }

        Groupbox:AddBlank(2);
        local DividerOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(1, -4, 0, 5);
            ZIndex = 5;
            Parent = Container;
        });

        local DividerInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = DividerOuter;
        });

        Library:AddToRegistry(DividerOuter, {
            BorderColor3 = 'Black';
        });

        Library:AddToRegistry(DividerInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Groupbox:AddBlank(9);
        Groupbox:Resize();
    end

    function Funcs:AddInput(Idx, Info)
        assert(Info.Text, 'AddInput: Missing `Text` string.')

        local Textbox = {
            Value = Info.Default or '';
            Numeric = Info.Numeric or false;
            Finished = Info.Finished or false;
            Type = 'Input';
            Callback = Info.Callback or function(Value) end;
        };

        local Groupbox = self;
        local Container = Groupbox.Container;

        local InputLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 0, 15);
            TextSize = 14;
            Text = Info.Text;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 5;
            Parent = Container;
        });

        Groupbox:AddBlank(1);

        local TextBoxOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(1, -4, 0, 20);
            ZIndex = 5;
            Parent = Container;
        });

        local TextBoxInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = TextBoxOuter;
        });

        Library:AddToRegistry(TextBoxInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:OnHighlight(TextBoxOuter, TextBoxOuter,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        if type(Info.Tooltip) == 'string' then
            Library:AddToolTip(Info.Tooltip, TextBoxOuter)
        end

        Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
            });
            Rotation = 90;
            Parent = TextBoxInner;
        });

        local Container = Library:Create('Frame', {
            BackgroundTransparency = 1;
            ClipsDescendants = true;

            Position = UDim2.new(0, 5, 0, 0);
            Size = UDim2.new(1, -5, 1, 0);

            ZIndex = 7;
            Parent = TextBoxInner;
        })

        local Box = Library:Create('TextBox', {
            BackgroundTransparency = 1;

            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromScale(5, 1),

            Font = Library.Font;
            PlaceholderColor3 = Color3.fromRGB(190, 190, 190);
            PlaceholderText = Info.Placeholder or '';

            Text = Info.Default or '';
            TextColor3 = Library.FontColor;
            TextSize = 14;
            TextStrokeTransparency = 0;
            TextXAlignment = Enum.TextXAlignment.Left;

            ZIndex = 7;
            Parent = Container;
        });

        Library:ApplyTextStroke(Box);

        function Textbox:SetValue(Text)
            if Info.MaxLength and #Text > Info.MaxLength then
                Text = Text:sub(1, Info.MaxLength);
            end;

            if Textbox.Numeric then
                if (not tonumber(Text)) and Text:len() > 0 then
                    Text = Textbox.Value
                end
            end

            Textbox.Value = Text;
            Box.Text = Text;

            Library:SafeCallback(Textbox.Callback, Textbox.Value);
            Library:SafeCallback(Textbox.Changed, Textbox.Value);
        end;

        if Textbox.Finished then
            Box.FocusLost:Connect(function(enter)
                if not enter then return end

                Textbox:SetValue(Box.Text);
                Library:AttemptSave();
            end)
        else
            Box:GetPropertyChangedSignal('Text'):Connect(function()
                Textbox:SetValue(Box.Text);
                Library:AttemptSave();
            end);
        end

        -- https://devforum.roblox.com/t/how-to-make-textboxes-follow-current-cursor-position/1368429/6
        -- thank you nicemike40 :)

        local function Update()
            local PADDING = 2
            local reveal = Container.AbsoluteSize.X

            if not Box:IsFocused() or Box.TextBounds.X <= reveal - 2 * PADDING then
                -- we aren't focused, or we fit so be normal
                Box.Position = UDim2.new(0, PADDING, 0, 0)
            else
                -- we are focused and don't fit, so adjust position
                local cursor = Box.CursorPosition
                if cursor ~= -1 then
                    -- calculate pixel width of text from start to cursor
                    local subtext = string.sub(Box.Text, 1, cursor-1)
                    local width = TextService:GetTextSize(subtext, Box.TextSize, Box.Font, Vector2.new(math.huge, math.huge)).X

                    -- check if we're inside the box with the cursor
                    local currentCursorPos = Box.Position.X.Offset + width

                    -- adjust if necessary
                    if currentCursorPos < PADDING then
                        Box.Position = UDim2.fromOffset(PADDING-width, 0)
                    elseif currentCursorPos > reveal - PADDING - 1 then
                        Box.Position = UDim2.fromOffset(reveal-width-PADDING-1, 0)
                    end
                end
            end
        end

        task.spawn(Update)

        Box:GetPropertyChangedSignal('Text'):Connect(Update)
        Box:GetPropertyChangedSignal('CursorPosition'):Connect(Update)
        Box.FocusLost:Connect(Update)
        Box.Focused:Connect(Update)

        Library:AddToRegistry(Box, {
            TextColor3 = 'FontColor';
        });

        function Textbox:OnChanged(Func)
            Textbox.Changed = Func;
            Func(Textbox.Value);
        end;

        Groupbox:AddBlank(5);
        Groupbox:Resize();

        Options[Idx] = Textbox;

        return Textbox;
    end;

    -- Risk shown on a toggle through its label color: Info.Risk = 'Risky' (yellow, unsafe) or 'Dangerous' (red).
    -- Info.Risky = true is the old Linoria flag and counts as 'Risky'. Toggle:SetRisk(level or nil) changes it later.
    local RiskKeys = { Risky = 'CautionColor'; Dangerous = 'RiskColor'; };
    local RiskNotes = { Risky = 'Risky'; Dangerous = 'Dangerous'; };
    local RiskAliases = {
        risky = 'Risky'; unsafe = 'Risky'; caution = 'Risky'; warning = 'Risky'; yellow = 'Risky';
        dangerous = 'Dangerous'; danger = 'Dangerous'; red = 'Dangerous';
    };

    local function NormalizeRisk(Value)
        if Value == true then
            return 'Risky';
        end;

        if type(Value) == 'string' then
            return RiskAliases[Value:lower()];
        end;

        return nil;
    end;

    function Funcs:AddToggle(Idx, Info)
        assert(Info.Text, 'AddInput: Missing `Text` string.')

        local Toggle = {
            Value = Info.Default or false;
            Type = 'Toggle';

            Callback = Info.Callback or function(Value) end;
            Addons = {},
            Risk = NormalizeRisk(Info.Risk or Info.Risky),
        };

        local Groupbox = self;
        local Container = Groupbox.Container;

        local ToggleOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(0, 13, 0, 13);
            ZIndex = 5;
            Parent = Container;
        });

        Library:AddToRegistry(ToggleOuter, {
            BorderColor3 = 'Black';
        });

        local ToggleInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = ToggleOuter;
        });

        Library:Shade(ToggleInner);

        Library:AddToRegistry(ToggleInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        local ToggleLabel = Library:CreateLabel({
            Size = UDim2.new(0, 216, 1, 0);
            Position = UDim2.new(1, 6, 0, 0);
            TextSize = 14;
            Text = Info.Text;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 6;
            Parent = ToggleInner;
        });

        Library:Create('UIListLayout', {
            Padding = UDim.new(0, 4);
            FillDirection = Enum.FillDirection.Horizontal;
            HorizontalAlignment = Enum.HorizontalAlignment.Right;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = ToggleLabel;
        });

        local ToggleRegion = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Size = UDim2.new(0, 170, 1, 0);
            ZIndex = 8;
            Parent = ToggleOuter;
        });

        Library:OnHighlight(ToggleRegion, ToggleOuter,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        -- the label spans the real box width, so colour and key pickers sit on the right edge in any column
        local function FitLabel()
            if Container.AbsoluteSize.X > 40 then
                ToggleLabel.Size = UDim2.new(0, Container.AbsoluteSize.X - 26, 1, 0);
            end;
        end;

        Library:GiveSignal(Container:GetPropertyChangedSignal('AbsoluteSize'):Connect(FitLabel));
        FitLabel();

        function Toggle:UpdateColors()
            Toggle:Display();
        end;

        Toggle.Outer = ToggleOuter; -- dependency boxes use it to draw their web up to this toggle

        do
            local Tip = Info.Tooltip;

            if Toggle.Risk then
                Tip = RiskNotes[Toggle.Risk] .. (type(Tip) == 'string' and (' - ' .. Tip) or '');
            end;

            if type(Tip) == 'string' then
                Library:AddToolTip(Tip, ToggleRegion)
            end;
        end;

        function Toggle:SetRisk(Level)
            Level = NormalizeRisk(Level);
            Toggle.Risk = Level;

            local Key = Level and RiskKeys[Level] or 'FontColor';

            Library:RemoveFromRegistry(ToggleLabel);
            ToggleLabel.TextColor3 = Library[Key];
            Library:AddToRegistry(ToggleLabel, { TextColor3 = Key });
        end;

        function Toggle:Display()
            Library:Tween(ToggleInner, {
                BackgroundColor3 = Toggle.Value and Library.AccentColor or Library.MainColor;
                BorderColor3 = Toggle.Value and Library.AccentColorDark or Library.OutlineColor;
            });

            Library.RegistryMap[ToggleInner].Properties.BackgroundColor3 = Toggle.Value and 'AccentColor' or 'MainColor';
            Library.RegistryMap[ToggleInner].Properties.BorderColor3 = Toggle.Value and 'AccentColorDark' or 'OutlineColor';
        end;

        function Toggle:OnChanged(Func)
            Toggle.Changed = Func;
            Func(Toggle.Value);
        end;

        function Toggle:SetValue(Bool)
            Bool = (not not Bool);

            Toggle.Value = Bool;
            Toggle:Display();

            for _, Addon in next, Toggle.Addons do
                if Addon.Type == 'KeyPicker' and Addon.SyncToggleState then
                    Addon.Toggled = Bool
                    Addon:Update()
                end
            end

            Library:SafeCallback(Toggle.Callback, Toggle.Value);
            Library:SafeCallback(Toggle.Changed, Toggle.Value);
            Library:UpdateDependencyBoxes();
        end;

        ToggleRegion.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                Toggle:SetValue(not Toggle.Value) -- Why was it not like this from the start?
                Library:AttemptSave();
            end;
        end);

        if Toggle.Risk then
            Toggle:SetRisk(Toggle.Risk);
        end;

        Toggle:Display();
        Groupbox:AddBlank(Info.BlankSize or 5 + 2);
        Groupbox:Resize();

        Toggle.TextLabel = ToggleLabel;
        Toggle.Container = Container;
        setmetatable(Toggle, BaseAddons);

        Toggles[Idx] = Toggle;

        Library:UpdateDependencyBoxes();

        return Toggle;
    end;

    function Funcs:AddSlider(Idx, Info)
        assert(Info.Default, 'AddSlider: Missing default value.');
        assert(Info.Text, 'AddSlider: Missing slider text.');
        assert(Info.Min, 'AddSlider: Missing minimum value.');
        assert(Info.Max, 'AddSlider: Missing maximum value.');
        assert(Info.Rounding, 'AddSlider: Missing rounding value.');

        local Slider = {
            Value = Info.Default;
            Min = Info.Min;
            Max = Info.Max;
            Rounding = Info.Rounding;
            Type = 'Slider';
            Callback = Info.Callback or function(Value) end;
        };

        local Groupbox = self;
        local Container = Groupbox.Container;

        if not Info.Compact then
            Library:CreateLabel({
                Size = UDim2.new(1, 0, 0, 10);
                TextSize = 14;
                Text = Info.Text;
                TextXAlignment = Enum.TextXAlignment.Left;
                TextYAlignment = Enum.TextYAlignment.Bottom;
                ZIndex = 5;
                Parent = Container;
            });

            Groupbox:AddBlank(3);
        end

        local SliderOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(1, -4, 0, 13);
            ZIndex = 5;
            Parent = Container;
        });

        Library:AddToRegistry(SliderOuter, {
            BorderColor3 = 'Black';
        });

        local SliderInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = SliderOuter;
        });

        Library:AddToRegistry(SliderInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        local Fill = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderColor3 = Library.AccentColorDark;
            Size = UDim2.new(0, 0, 1, 0);
            ZIndex = 7;
            Parent = SliderInner;
        });

        Library:Shade(Fill);
        Library:Shade(HideBorderRight);

        Library:AddToRegistry(Fill, {
            BackgroundColor3 = 'AccentColor';
            BorderColor3 = 'AccentColorDark';
        });

        local HideBorderRight = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Position = UDim2.new(1, 0, 0, 0);
            Size = UDim2.new(0, 1, 1, 0);
            ZIndex = 8;
            Parent = Fill;
        });

        Library:AddToRegistry(HideBorderRight, {
            BackgroundColor3 = 'AccentColor';
        });

        local DisplayLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 1, 0);
            TextSize = 14;
            Text = 'Infinite';
            ZIndex = 9;
            Parent = SliderInner;
        });

        Library:OnHighlight(SliderOuter, SliderOuter,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        if type(Info.Tooltip) == 'string' then
            Library:AddToolTip(Info.Tooltip, SliderOuter)
        end

        function Slider:UpdateColors()
            Fill.BackgroundColor3 = Library.AccentColor;
            Fill.BorderColor3 = Library.AccentColorDark;
        end;

        function Slider:Display()
            local Suffix = Info.Suffix or '';

            if Info.Compact then
                DisplayLabel.Text = Info.Text .. ': ' .. Slider.Value .. Suffix
            elseif Info.HideMax then
                DisplayLabel.Text = string.format('%s', Slider.Value .. Suffix)
            else
                DisplayLabel.Text = string.format('%s/%s', Slider.Value .. Suffix, Slider.Max .. Suffix);
            end

            local Alpha = 0;

            if Slider.Max > Slider.Min then
                Alpha = math.clamp((Slider.Value - Slider.Min) / (Slider.Max - Slider.Min), 0, 1);
            end;

            Library:Tween(Fill, { Size = UDim2.new(Alpha, 0, 1, 0); }, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out));

            HideBorderRight.Visible = not (Alpha == 0 or Alpha == 1);
        end;

        function Slider:OnChanged(Func)
            Slider.Changed = Func;
            Func(Slider.Value);
        end;

        local function Round(Value)
            if Slider.Rounding == 0 then
                return math.floor(Value);
            end;


            return tonumber(string.format('%.' .. Slider.Rounding .. 'f', Value))
        end;

        function Slider:GetValueFromXOffset(X)
            return Round(Library:MapValue(X, 0, math.max(1, SliderInner.AbsoluteSize.X), Slider.Min, Slider.Max));
        end;

        function Slider:SetValue(Str)
            local Num = tonumber(Str);

            if (not Num) then
                return;
            end;

            Num = math.clamp(Num, Slider.Min, Slider.Max);

            Slider.Value = Num;
            Slider:Display();

            Library:SafeCallback(Slider.Callback, Slider.Value);
            Library:SafeCallback(Slider.Changed, Slider.Value);
        end;

        SliderInner.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                while InputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) do
                    local nX = math.clamp(Mouse.X - SliderInner.AbsolutePosition.X, 0, SliderInner.AbsoluteSize.X);

                    local nValue = Slider:GetValueFromXOffset(nX);
                    local OldValue = Slider.Value;
                    Slider.Value = nValue;

                    Slider:Display();

                    if nValue ~= OldValue then
                        Library:SafeCallback(Slider.Callback, Slider.Value);
                        Library:SafeCallback(Slider.Changed, Slider.Value);
                    end;

                    RenderStepped:Wait();
                end;

                Library:AttemptSave();
            end;
        end);

        Slider:Display();
        Groupbox:AddBlank(Info.BlankSize or 6);
        Groupbox:Resize();

        Options[Idx] = Slider;

        return Slider;
    end;

    function Funcs:AddDropdown(Idx, Info)
        if Info.SpecialType == 'Player' then
            Info.Values = GetPlayersString();
            Info.AllowNull = true;
        elseif Info.SpecialType == 'Team' then
            Info.Values = GetTeamsString();
            Info.AllowNull = true;
        end;

        assert(Info.Values, 'AddDropdown: Missing dropdown value list.');
        assert(Info.AllowNull or Info.Default, 'AddDropdown: Missing default value. Pass `AllowNull` as true if this was intentional.')

        if (not Info.Text) then
            Info.Compact = true;
        end;

        local Dropdown = {
            Values = Info.Values;
            Value = Info.Multi and {};
            Multi = Info.Multi;
            Type = 'Dropdown';
            SpecialType = Info.SpecialType; -- can be either 'Player' or 'Team'
            Callback = Info.Callback or function(Value) end;
        };

        local Groupbox = self;
        local Container = Groupbox.Container;

        local RelativeOffset = 0;

        if not Info.Compact then
            local DropdownLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 0, 10);
                TextSize = 14;
                Text = Info.Text;
                TextXAlignment = Enum.TextXAlignment.Left;
                TextYAlignment = Enum.TextYAlignment.Bottom;
                ZIndex = 5;
                Parent = Container;
            });

            Groupbox:AddBlank(3);
        end

        for _, Element in next, Container:GetChildren() do
            if not Element:IsA('UIListLayout') then
                RelativeOffset = RelativeOffset + Element.Size.Y.Offset;
            end;
        end;

        local DropdownOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Size = UDim2.new(1, -4, 0, 20);
            ZIndex = 5;
            Parent = Container;
        });

        Library:AddToRegistry(DropdownOuter, {
            BorderColor3 = 'Black';
        });

        local DropdownInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = DropdownOuter;
        });

        Library:AddToRegistry(DropdownInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
            });
            Rotation = 90;
            Parent = DropdownInner;
        });

        local DropdownArrow = Library:Create('ImageLabel', {
            AnchorPoint = Vector2.new(0, 0.5);
            BackgroundTransparency = 1;
            Position = UDim2.new(1, -16, 0.5, 0);
            Size = UDim2.new(0, 12, 0, 12);
            Image = 'http://www.roblox.com/asset/?id=6282522798';
            ZIndex = 8;
            Parent = DropdownInner;
        });

        local ItemList = Library:CreateLabel({
            Position = UDim2.new(0, 5, 0, 0);
            Size = UDim2.new(1, -5, 1, 0);
            TextSize = 14;
            Text = '--';
            TextXAlignment = Enum.TextXAlignment.Left;
            TextWrapped = true;
            ZIndex = 7;
            Parent = DropdownInner;
        });

        Library:OnHighlight(DropdownOuter, DropdownOuter,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        if type(Info.Tooltip) == 'string' then
            Library:AddToolTip(Info.Tooltip, DropdownOuter)
        end

        local MAX_DROPDOWN_ITEMS = 8;
        local ListSize = UDim2.new();

        local ListOuter = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            ZIndex = 20;
            ClipsDescendants = true;
            Visible = false;
            Parent = Library:GetGui(Container);
        });

        local function RecalculateListPosition()
            ListOuter.Position = UDim2.fromOffset(DropdownOuter.AbsolutePosition.X, DropdownOuter.AbsolutePosition.Y + DropdownOuter.Size.Y.Offset + 1);
        end;

        local function RecalculateListSize(YSize)
            ListSize = UDim2.fromOffset(DropdownOuter.AbsoluteSize.X, YSize or (MAX_DROPDOWN_ITEMS * 20 + 2));
            ListOuter.Size = ListSize;
        end;

        RecalculateListPosition();
        RecalculateListSize();

        DropdownOuter:GetPropertyChangedSignal('AbsolutePosition'):Connect(RecalculateListPosition);

        local ListInner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 21;
            Parent = ListOuter;
        });

        Library:AddToRegistry(ListInner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        local Scrolling = Library:Create('ScrollingFrame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            CanvasSize = UDim2.new(0, 0, 0, 0);
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 21;
            Parent = ListInner;

            TopImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png',
            BottomImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png',

            ScrollBarThickness = 3,
            ScrollBarImageColor3 = Library.AccentColor,
        });

        Library:AddToRegistry(Scrolling, {
            ScrollBarImageColor3 = 'AccentColor'
        })

        Library:Create('UIListLayout', {
            Padding = UDim.new(0, 0);
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Scrolling;
        });

        function Dropdown:Display()
            local Values = Dropdown.Values;
            local Str = '';

            if Info.Multi then
                for Idx, Value in next, Values do
                    if Dropdown.Value[Value] then
                        Str = Str .. Value .. ', ';
                    end;
                end;

                Str = Str:sub(1, #Str - 2);
            else
                Str = Dropdown.Value or '';
            end;

            ItemList.Text = (Str == '' and '--' or Str);
        end;

        function Dropdown:GetActiveValues()
            if Info.Multi then
                local T = {};

                for Value, Bool in next, Dropdown.Value do
                    table.insert(T, Value);
                end;

                return T;
            else
                return Dropdown.Value and 1 or 0;
            end;
        end;

        function Dropdown:BuildDropdownList()
            local Values = Dropdown.Values;
            local Buttons = {};

            for _, Element in next, Scrolling:GetChildren() do
                if not Element:IsA('UIListLayout') then
                    Element:Destroy();
                end;
            end;

            local Count = 0;

            for Idx, Value in next, Values do
                local Table = {};

                Count = Count + 1;

                local Button = Library:Create('Frame', {
                    BackgroundColor3 = Library.MainColor;
                    BorderColor3 = Library.OutlineColor;
                    BorderMode = Enum.BorderMode.Middle;
                    Size = UDim2.new(1, -1, 0, 20);
                    ZIndex = 23;
                    Active = true,
                    Parent = Scrolling;
                });

                Library:AddToRegistry(Button, {
                    BackgroundColor3 = 'MainColor';
                    BorderColor3 = 'OutlineColor';
                });

                local ButtonLabel = Library:CreateLabel({
                    Active = false;
                    Size = UDim2.new(1, -6, 1, 0);
                    Position = UDim2.new(0, 6, 0, 0);
                    TextSize = 14;
                    Text = Value;
                    TextXAlignment = Enum.TextXAlignment.Left;
                    ZIndex = 25;
                    Parent = Button;
                });

                Library:OnHighlight(Button, Button,
                    { BorderColor3 = 'AccentColor', ZIndex = 24 },
                    { BorderColor3 = 'OutlineColor', ZIndex = 23 }
                );

                local Selected;

                if Info.Multi then
                    Selected = Dropdown.Value[Value];
                else
                    Selected = Dropdown.Value == Value;
                end;

                function Table:UpdateButton()
                    if Info.Multi then
                        Selected = Dropdown.Value[Value];
                    else
                        Selected = Dropdown.Value == Value;
                    end;

                    ButtonLabel.TextColor3 = Selected and Library.AccentColor or Library.FontColor;
                    Library.RegistryMap[ButtonLabel].Properties.TextColor3 = Selected and 'AccentColor' or 'FontColor';
                end;

                ButtonLabel.InputBegan:Connect(function(Input)
                    if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                        local Try = not Selected;

                        if Dropdown:GetActiveValues() == 1 and (not Try) and (not Info.AllowNull) then
                        else
                            if Info.Multi then
                                Selected = Try;

                                if Selected then
                                    Dropdown.Value[Value] = true;
                                else
                                    Dropdown.Value[Value] = nil;
                                end;
                            else
                                Selected = Try;

                                if Selected then
                                    Dropdown.Value = Value;
                                else
                                    Dropdown.Value = nil;
                                end;

                                for _, OtherButton in next, Buttons do
                                    OtherButton:UpdateButton();
                                end;
                            end;

                            Table:UpdateButton();
                            Dropdown:Display();

                            Library:SafeCallback(Dropdown.Callback, Dropdown.Value);
                            Library:SafeCallback(Dropdown.Changed, Dropdown.Value);

                            Library:AttemptSave();
                        end;
                    end;
                end);

                Table:UpdateButton();
                Dropdown:Display();

                Buttons[Button] = Table;
            end;

            Scrolling.CanvasSize = UDim2.fromOffset(0, (Count * 20) + 1);

            local Y = math.clamp(Count * 20, 0, MAX_DROPDOWN_ITEMS * 20) + 1;
            RecalculateListSize(Y);
        end;

        function Dropdown:SetValues(NewValues)
            if NewValues then
                Dropdown.Values = NewValues;
            end;

            Dropdown:BuildDropdownList();
        end;

        -- The list grows from the field on open and shrinks back into it on close. Opening again mid-close continues
        -- from the current height. The list only becomes invisible once the close tween has finished.
        local ListTween = nil;

        function Dropdown:OpenDropdown()
            if ListTween then
                ListTween:Cancel();
                ListTween = nil;
            end;

            if not ListOuter.Visible then
                ListOuter.Size = UDim2.fromOffset(ListSize.X.Offset, 0);
                ListOuter.Visible = true;
            end;

            Library.OpenedFrames[ListOuter] = true;
            ListTween = Library:Tween(ListOuter, { Size = ListSize; }, DropdownOpenTween);
            Library:Tween(DropdownArrow, { Rotation = 180; }, DropdownOpenTween);
        end;

        function Dropdown:CloseDropdown()
            if not Library.OpenedFrames[ListOuter] then
                return;
            end;

            Library.OpenedFrames[ListOuter] = nil;

            if ListTween then
                ListTween:Cancel();
            end;

            local Tween = Library:Tween(ListOuter, { Size = UDim2.fromOffset(ListSize.X.Offset, 0); }, DropdownCloseTween);
            ListTween = Tween;

            Tween.Completed:Connect(function(State)
                if ListTween == Tween and State == Enum.PlaybackState.Completed then
                    ListTween = nil;
                    ListOuter.Visible = false;
                end;
            end);

            Library:Tween(DropdownArrow, { Rotation = 0; }, DropdownCloseTween);
        end;

        function Dropdown:OnChanged(Func)
            Dropdown.Changed = Func;
            Func(Dropdown.Value);
        end;

        function Dropdown:SetValue(Val)
            if Dropdown.Multi then
                local nTable = {};

                for Value, Bool in next, Val do
                    if table.find(Dropdown.Values, Value) then
                        nTable[Value] = true
                    end;
                end;

                Dropdown.Value = nTable;
            else
                if (not Val) then
                    Dropdown.Value = nil;
                elseif table.find(Dropdown.Values, Val) then
                    Dropdown.Value = Val;
                end;
            end;

            Dropdown:BuildDropdownList();

            Library:SafeCallback(Dropdown.Callback, Dropdown.Value);
            Library:SafeCallback(Dropdown.Changed, Dropdown.Value);
        end;

        DropdownOuter.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                if Library.OpenedFrames[ListOuter] then
                    Dropdown:CloseDropdown();
                else
                    Dropdown:OpenDropdown();
                end;
            end;
        end);

        InputService.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                local AbsPos, AbsSize = ListOuter.AbsolutePosition, ListOuter.AbsoluteSize;

                if Mouse.X < AbsPos.X or Mouse.X > AbsPos.X + AbsSize.X
                    or Mouse.Y < (AbsPos.Y - 20 - 1) or Mouse.Y > AbsPos.Y + AbsSize.Y then

                    Dropdown:CloseDropdown();
                end;
            end;
        end);

        Dropdown:BuildDropdownList();
        Dropdown:Display();

        local Defaults = {}

        if type(Info.Default) == 'string' then
            local Idx = table.find(Dropdown.Values, Info.Default)
            if Idx then
                table.insert(Defaults, Idx)
            end
        elseif type(Info.Default) == 'table' then
            for _, Value in next, Info.Default do
                local Idx = table.find(Dropdown.Values, Value)
                if Idx then
                    table.insert(Defaults, Idx)
                end
            end
        elseif type(Info.Default) == 'number' and Dropdown.Values[Info.Default] ~= nil then
            table.insert(Defaults, Info.Default)
        end

        if next(Defaults) then
            for i = 1, #Defaults do
                local Index = Defaults[i]
                if Info.Multi then
                    Dropdown.Value[Dropdown.Values[Index]] = true
                else
                    Dropdown.Value = Dropdown.Values[Index];
                end

                if (not Info.Multi) then break end
            end

            Dropdown:BuildDropdownList();
            Dropdown:Display();
        end

        Groupbox:AddBlank(Info.BlankSize or 5);
        Groupbox:Resize();

        Options[Idx] = Dropdown;

        return Dropdown;
    end;

    -- Dependency boxes open and close with an animation: the box grows from zero height while its contents fade in
    -- (and the reverse on close). A thin web (a trunk with one short branch per control) links the box to the toggle
    -- it depends on. Dependencies on things other than toggles are not supported, as before.
    function Funcs:AddDependencyBox()
        local Depbox = {
            Dependencies = {};
            Target = nil; -- nil until the first Update, true = open, false = closed
            Ready = false; -- false while the box is being built: changes then apply instantly instead of animating
        };

        local Groupbox = self;
        local Container = Groupbox.Container;

        local Holder = Library:Create('Frame', {
            Name = 'DepboxHolder';
            BackgroundTransparency = 1;
            Size = UDim2.new(1, 0, 0, 0);
            Visible = false;
            Parent = Container;
        });

        local Frame = Library:Create('Frame', {
            BackgroundTransparency = 1;
            ClipsDescendants = true;
            Position = UDim2.fromOffset(DepboxIndent, 0);
            Size = UDim2.new(1, -DepboxIndent, 1, 0);
            Visible = true;
            Parent = Holder;
        });

        local Layout = Library:Create('UIListLayout', {
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Frame;
        });

        local Progress = Instance.new('NumberValue'); -- 0 closed, 1 open
        local ProgressTween = nil;

        local TrunkX = 6; -- centre of a toggle's checkbox
        local WebTransparency = 0.35;

        local function NewWebLine()
            local Line = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderSizePixel = 0;
                Visible = false;
                ZIndex = 6;
                Parent = Holder;
            });

            Library:AddToRegistry(Line, { BackgroundColor3 = 'AccentColor'; });

            return Line;
        end;

        local Trunk = NewWebLine();
        local Branches = {};

        -- px between the bottom of the controlling toggle and the top of this box (0 if it is not right above)
        local function GapAboveBox()
            local Dependency = Depbox.Dependencies[1];
            local Outer = Dependency and Dependency[1] and Dependency[1].Outer;

            if not Outer or Outer.Parent ~= Container then
                return 0;
            end;

            local Gap, Found = 0, false;

            for _, Child in next, Container:GetChildren() do
                if Child == Holder then
                    break;
                elseif Child == Outer then
                    Found = true;
                elseif Found and not Child:IsA('UIListLayout') and Child.Visible then
                    Gap = Gap + Child.Size.Y.Offset;
                end;
            end;

            return (Found and Gap <= 24) and Gap or 0;
        end;

        local function UpdateWeb(Height, Alpha)
            local Anchors, Run = {}, 0;

            for _, Child in next, Frame:GetChildren() do
                if not Child:IsA('UIListLayout') and Child.Visible then
                    local ChildHeight = Child.Size.Y.Offset;

                    -- one branch per control (toggles, dropdowns, sliders, inputs, buttons); blanks, labels and nested boxes get none
                    if Child:IsA('Frame') and Child.Name ~= 'DepboxHolder' and ChildHeight >= 12 and #Child:GetChildren() > 0 then
                        table.insert(Anchors, Run + math.floor(ChildHeight / 2));
                    end;

                    Run = Run + ChildHeight;
                end;
            end;

            local Last = Anchors[#Anchors];

            if Alpha <= 0.001 or not Last then
                Trunk.Visible = false;

                for _, Branch in next, Branches do
                    Branch.Visible = false;
                end;

                return;
            end;

            local Gap = GapAboveBox();
            local Transparency = 1 - (1 - WebTransparency) * Alpha;

            Trunk.Position = UDim2.fromOffset(TrunkX, -Gap);
            Trunk.Size = UDim2.fromOffset(1, math.min(Height, Last + 1) + Gap);
            Trunk.BackgroundTransparency = Transparency;
            Trunk.Visible = true;

            for Index, AnchorY in next, Anchors do
                local Branch = Branches[Index];

                if not Branch then
                    Branch = NewWebLine();
                    Branches[Index] = Branch;
                end;

                Branch.Position = UDim2.fromOffset(TrunkX, AnchorY);
                Branch.Size = UDim2.fromOffset(DepboxIndent - TrunkX - 1, 1);
                Branch.BackgroundTransparency = Transparency;
                Branch.Visible = AnchorY < Height; -- a branch appears once the box has grown down to it
            end;

            for Index = #Anchors + 1, #Branches do
                Branches[Index].Visible = false;
            end;
        end;

        function Depbox:Resize()
            local Alpha = Progress.Value;
            local Height = math.floor(Layout.AbsoluteContentSize.Y * Alpha + 0.5);

            Holder.Size = UDim2.new(1, 0, 0, Height);
            Holder.Visible = (Depbox.Target == true) or Alpha > 0.001;

            UpdateWeb(Height, Alpha);
            Groupbox:Resize();
        end;

        Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(function()
            Depbox:Resize();
        end);

        Progress:GetPropertyChangedSignal('Value'):Connect(function()
            Depbox:Resize();
        end);

        function Depbox:Update()
            local Show = true;

            for _, Dependency in next, Depbox.Dependencies do
                local Elem = Dependency[1];
                local Value = Dependency[2];

                if Elem.Type == 'Toggle' and Elem.Value ~= Value then
                    Show = false;
                    break;
                end;
            end;

            -- called for every toggle change in the whole UI, so only act when this box's state actually flips
            if Show == Depbox.Target then
                Depbox:Resize();
                return;
            end;

            Depbox.Target = Show;

            if ProgressTween then
                ProgressTween:Cancel();
                ProgressTween = nil;
            end;

            if not Depbox.Ready then
                Progress.Value = Show and 1 or 0;
                Depbox:Resize();
                return;
            end;

            Holder.Visible = true;

            if Show then
                Library:FadeGui(Frame, true, 0.28);
            else
                Library:FadeGui(Frame, false, 0.18);
            end;

            ProgressTween = Library:Tween(Progress, { Value = Show and 1 or 0; }, Show and DepboxOpenTween or DepboxCloseTween);
            Depbox:Resize();
        end;

        function Depbox:SetupDependencies(Dependencies)
            for _, Dependency in next, Dependencies do
                assert(type(Dependency) == 'table', 'SetupDependencies: Dependency is not of type `table`.');
                assert(Dependency[1], 'SetupDependencies: Dependency is missing element argument.');
                assert(Dependency[2] ~= nil, 'SetupDependencies: Dependency is missing value argument.');
            end;

            Depbox.Dependencies = Dependencies;

            -- first state is applied instantly; only later changes animate
            Depbox.Ready = false;
            Depbox.Target = nil;
            Depbox:Update();
            Depbox.Ready = true;
        end;

        Depbox.Container = Frame;

        setmetatable(Depbox, BaseGroupbox);

        table.insert(Library.DependencyBoxes, Depbox);

        return Depbox;
    end;

    BaseGroupbox.__index = Funcs;
    BaseGroupbox.__namecall = function(Table, Key, ...)
        return Funcs[Key](...);
    end;
end;

-- < Create other UI elements >
do
    Library.NotificationArea = Library:Create('Frame', {
        BackgroundTransparency = 1;
        Position = UDim2.new(0, 0, 0, 40);
        Size = UDim2.new(0, 300, 0, 200);
        ZIndex = 100;
        Parent = Library.HudGui;
    });

    Library:Create('UIListLayout', {
        Padding = UDim.new(0, 4);
        FillDirection = Enum.FillDirection.Vertical;
        SortOrder = Enum.SortOrder.LayoutOrder;
        Parent = Library.NotificationArea;
    });

    local WatermarkOuter = Library:Create('Frame', {
        BorderColor3 = Color3.new(0, 0, 0);
        Position = UDim2.new(0, 100, 0, -25);
        Size = UDim2.new(0, 213, 0, 20);
        ZIndex = 200;
        Visible = false;
        Parent = Library.HudGui;
    });

    local WatermarkInner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.AccentColor;
        BorderMode = Enum.BorderMode.Inset;
        Size = UDim2.new(1, 0, 1, 0);
        ZIndex = 201;
        Parent = WatermarkOuter;
    });

    Library:AddToRegistry(WatermarkInner, {
        BorderColor3 = 'AccentColor';
    });

    local InnerFrame = Library:Create('Frame', {
        BackgroundColor3 = Color3.new(1, 1, 1);
        BorderSizePixel = 0;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 202;
        Parent = WatermarkInner;
    });

    local Gradient = Library:Create('UIGradient', {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
            ColorSequenceKeypoint.new(1, Library.MainColor),
        });
        Rotation = -90;
        Parent = InnerFrame;
    });

    Library:AddToRegistry(Gradient, {
        Color = function()
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                ColorSequenceKeypoint.new(1, Library.MainColor),
            });
        end
    });

    local WatermarkLabel = Library:CreateLabel({
        Position = UDim2.new(0, 5, 0, 0);
        Size = UDim2.new(1, -4, 1, 0);
        TextSize = 14;
        TextXAlignment = Enum.TextXAlignment.Left;
        ZIndex = 203;
        Parent = InnerFrame;
    });

    Library.Watermark = WatermarkOuter;
    Library.WatermarkText = WatermarkLabel;
    Library:MakeDraggable(Library.Watermark);



    local KeybindOuter = Library:Create('Frame', {
        AnchorPoint = Vector2.new(0, 0.5);
        BackgroundColor3 = Color3.new(0, 0, 0);
        BorderSizePixel = 0;
        Position = UDim2.new(0, 10, 0.5, 0);
        Size = UDim2.new(0, 190, 0, 32);
        Visible = false;
        ZIndex = 100;
        Parent = Library.HudGui;
    });

    local KeybindInner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.OutlineColor;
        BorderMode = Enum.BorderMode.Inset;
        ClipsDescendants = true;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 101;
        Parent = KeybindOuter;
    });

    Library:AddToRegistry(KeybindInner, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'OutlineColor';
    }, true);

    Library:Create('UIGradient', {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 190, 190))
        });
        Rotation = 90;
        Parent = KeybindInner;
    });

    -- soft accent glow under the top line
    local KeybindGlow = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, 0, 0, 2);
        Size = UDim2.new(1, 0, 0, 16);
        ZIndex = 102;
        Parent = KeybindInner;
    });

    Library:Create('UIGradient', {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.8),
            NumberSequenceKeypoint.new(1, 1),
        });
        Rotation = 90;
        Parent = KeybindGlow;
    });

    Library:AddToRegistry(KeybindGlow, { BackgroundColor3 = 'AccentColor'; }, true);

    local KeybindLine = Library:Create('Frame', {
        BackgroundColor3 = Color3.new(1, 1, 1);
        BorderSizePixel = 0;
        Size = UDim2.new(1, 0, 0, 2);
        ZIndex = 103;
        Parent = KeybindInner;
    });

    local KeybindLineGradient = Library:Create('UIGradient', {
        Color = Library:GetAccentSequence();
        Parent = KeybindLine;
    });

    Library:AddToRegistry(KeybindLineGradient, {
        Color = function() return Library:GetAccentSequence(); end;
    }, true);

    local KeybindMarker = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Position = UDim2.fromOffset(8, 10);
        Size = UDim2.fromOffset(4, 4);
        ZIndex = 104;
        Parent = KeybindInner;
    });

    Library:AddToRegistry(KeybindMarker, { BackgroundColor3 = 'AccentColor'; }, true);

    local KeybindLabel = Library:CreateLabel({
        Position = UDim2.fromOffset(18, 3);
        Size = UDim2.new(1, -60, 0, 18);
        Text = 'Keybinds';
        TextXAlignment = Enum.TextXAlignment.Left;
        ZIndex = 104;
        Parent = KeybindInner;
    }, true);

    local KeybindCount = Library:CreateLabel({
        AnchorPoint = Vector2.new(1, 0);
        Position = UDim2.new(1, -8, 0, 3);
        Size = UDim2.fromOffset(40, 18);
        Text = '0/0';
        TextTransparency = 0.45;
        TextXAlignment = Enum.TextXAlignment.Right;
        ZIndex = 104;
        Parent = KeybindInner;
    }, true);

    local KeybindDivider = Library:Create('Frame', {
        BackgroundColor3 = Library.OutlineColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, 6, 0, 25);
        Size = UDim2.new(1, -12, 0, 1);
        ZIndex = 103;
        Parent = KeybindInner;
    });

    Library:Create('UIGradient', {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1),
        });
        Parent = KeybindDivider;
    });

    Library:AddToRegistry(KeybindDivider, { BackgroundColor3 = 'OutlineColor'; }, true);

    local KeybindContainer = Library:Create('Frame', {
        BackgroundTransparency = 1;
        Position = UDim2.new(0, 0, 0, 28);
        Size = UDim2.new(1, 0, 1, -28);
        ZIndex = 1;
        Parent = KeybindInner;
    });

    Library:Create('UIListLayout', {
        FillDirection = Enum.FillDirection.Vertical;
        SortOrder = Enum.SortOrder.LayoutOrder;
        Parent = KeybindContainer;
    });

    Library.KeybindFrame = KeybindOuter;
    Library.KeybindContainer = KeybindContainer;
    Library.KeybindCount = KeybindCount;
    Library:MakeDraggable(KeybindOuter);
end;

-- Sizes the keybind list to its rows (header 28, rows 18, 4 of padding) and refreshes the active counter.
local KeybindTween = TweenInfo.new(0.15, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);

function Library:UpdateKeybindList()
    local Frame, Container = Library.KeybindFrame, Library.KeybindContainer;

    if not (Frame and Container) then
        return;
    end;

    local Rows, Active, Width = 0, 0, 0;

    for _, Row in next, Container:GetChildren() do
        if Row:IsA('Frame') and Row.Visible then
            Rows = Rows + 1;

            if Row:GetAttribute('Active') then
                Active = Active + 1;
            end;

            Width = math.max(Width, Row:GetAttribute('MinWidth') or 0);
        end;
    end;

    Library.KeybindCount.Text = Active .. '/' .. Rows;

    local Target = UDim2.fromOffset(math.max(Width + 2, 170), 28 + Rows * 18 + 4 + 2);

    if Frame.Size ~= Target then
        Library:Tween(Frame, { Size = Target; }, KeybindTween);
    end;
end;

function Library:SetWatermarkVisibility(Bool)
    Library.Watermark.Visible = Bool;
end;

function Library:SetWatermark(Text)
    local X, Y = Library:GetTextBounds(Text, Library.Font, 14);
    Library.Watermark.Size = UDim2.new(0, X + 15, 0, (Y * 1.5) + 3);
    Library:SetWatermarkVisibility(true)

    Library.WatermarkText.Text = Text;
end;

function Library:Notify(Text, Time)
    local XSize, YSize = Library:GetTextBounds(Text, Library.Font, 14);

    YSize = YSize + 7

    local NotifyOuter = Library:Create('Frame', {
        BorderColor3 = Color3.new(0, 0, 0);
        Position = UDim2.new(0, 100, 0, 10);
        Size = UDim2.new(0, 0, 0, YSize);
        ClipsDescendants = true;
        ZIndex = 100;
        Parent = Library.NotificationArea;
    });

    local NotifyInner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.OutlineColor;
        BorderMode = Enum.BorderMode.Inset;
        Size = UDim2.new(1, 0, 1, 0);
        ZIndex = 101;
        Parent = NotifyOuter;
    });

    Library:AddToRegistry(NotifyInner, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'OutlineColor';
    }, true);

    local InnerFrame = Library:Create('Frame', {
        BackgroundColor3 = Color3.new(1, 1, 1);
        BorderSizePixel = 0;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 102;
        Parent = NotifyInner;
    });

    local Gradient = Library:Create('UIGradient', {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
            ColorSequenceKeypoint.new(1, Library.MainColor),
        });
        Rotation = -90;
        Parent = InnerFrame;
    });

    Library:AddToRegistry(Gradient, {
        Color = function()
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0, Library:GetDarkerColor(Library.MainColor)),
                ColorSequenceKeypoint.new(1, Library.MainColor),
            });
        end
    });

    local NotifyLabel = Library:CreateLabel({
        Position = UDim2.new(0, 4, 0, 0);
        Size = UDim2.new(1, -4, 1, 0);
        Text = Text;
        TextXAlignment = Enum.TextXAlignment.Left;
        TextSize = 14;
        ZIndex = 103;
        Parent = InnerFrame;
    });

    local LeftColor = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, -1, 0, -1);
        Size = UDim2.new(0, 3, 1, 2);
        ZIndex = 104;
        Parent = NotifyOuter;
    });

    Library:AddToRegistry(LeftColor, {
        BackgroundColor3 = 'AccentColor';
    }, true);

    pcall(NotifyOuter.TweenSize, NotifyOuter, UDim2.new(0, XSize + 8 + 4, 0, YSize), 'Out', 'Quad', 0.4, true);

    task.spawn(function()
        wait(Time or 5);

        pcall(NotifyOuter.TweenSize, NotifyOuter, UDim2.new(0, 0, 0, YSize), 'Out', 'Quad', 0.4, true);

        wait(0.4);

        NotifyOuter:Destroy();
    end);
end;

-- < Window manager helpers >

function Library:NextOrder()
    Library.TopOrder = Library.TopOrder + 1;
    return Library.TopOrder;
end;

-- Returns the ScreenGui an element lives in, so popups open in the same gui (and display order) as their owner.
function Library:GetGui(Inst)
    local Found = Inst and Inst:FindFirstAncestorWhichIsA('ScreenGui');
    return Found or ScreenGui;
end;

function Library:GetModalElement()
    if not Library.ModalElement then
        Library.ModalElement = Library:Create('TextButton', {
            BackgroundTransparency = 1;
            Size = UDim2.new(0, 0, 0, 0);
            Visible = true;
            Text = '';
            Modal = false;
            Parent = ScreenGui;
        });
    end;

    return Library.ModalElement;
end;

-- The mouse stays free while the main menu or any floating window is open.
function Library:UpdateModal()
    Library:GetModalElement().Modal = Library.MenuOpen or Library.FloatOpenCount > 0;
end;

function Library:CloseOpenedFramesIn(Gui)
    for Frame, _ in next, Library.OpenedFrames do
        if Frame:IsDescendantOf(Gui) then
            Frame.Visible = false;
            Library.OpenedFrames[Frame] = nil;
        end;
    end;
end;

function Library:SetTheme(Theme)
    for _, Key in next, { 'FontColor', 'MainColor', 'BackgroundColor', 'AccentColor', 'OutlineColor', 'RiskColor', 'CautionColor' } do
        if typeof(Theme[Key]) == 'Color3' then
            Library[Key] = Theme[Key];
        end;
    end;

    Library.AccentColorDark = Library:GetDarkerColor(Library.AccentColor);
    Library:UpdateColorsUsingRegistry();
end;

-- A separate draggable window with the same look as the main menu.
-- Config: Title, Size (UDim2), Position (UDim2), Id (string).
-- Window.Body is the content frame. Window:AddGroupbox(Name) fills it with the usual widgets (AddToggle etc.).
function Library:CreateFloatingWindow(Config)
    if type(Config) ~= 'table' then Config = {}; end;

    if type(Config.Title) ~= 'string' then Config.Title = 'Window'; end;
    if typeof(Config.Size) ~= 'UDim2' then Config.Size = UDim2.fromOffset(320, 360); end;
    if typeof(Config.Position) ~= 'UDim2' then Config.Position = UDim2.fromOffset(200, 120); end;

    local Window = {
        Type = 'FloatingWindow';
        Id = Config.Id;
        Visible = false;
        Destroyed = false;
        Groupboxes = {};
        Connections = {};
        OnVisibilityChanged = nil;
        AutoSize = Config.AutoSize == true;
        MaxHeight = tonumber(Config.MaxHeight) or 640;
        HideToken = 0;
    };

    local Gui = Instance.new('ScreenGui');
    ProtectGui(Gui);

    Gui.Name = 'LinoriaWindow';
    Gui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
    Gui.ResetOnSpawn = false;
    Gui.DisplayOrder = Library:NextOrder();
    Gui.Enabled = false;
    Gui.Parent = CoreGui;

    table.insert(Window.Connections, Gui.DescendantRemoving:Connect(function(Inst)
        if Library.RegistryMap[Inst] then
            Library:RemoveFromRegistry(Inst);
        end;
    end));

    local Outer = Library:Create('Frame', {
        BackgroundColor3 = Color3.new(0, 0, 0);
        BorderSizePixel = 0;
        Position = Config.Position;
        Size = Config.Size;
        ZIndex = 1;
        Parent = Gui;
    });

    local Inner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.AccentColor;
        BorderMode = Enum.BorderMode.Inset;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 1;
        Parent = Outer;
    });

    Library:AddToRegistry(Inner, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'AccentColor';
    });

    local TitleLabel = Library:CreateLabel({
        Position = UDim2.new(0, 7, 0, 0);
        Size = UDim2.new(1, -44, 0, 25);
        Text = Config.Title;
        TextXAlignment = Enum.TextXAlignment.Left;
        TextTruncate = Enum.TextTruncate.AtEnd;
        ZIndex = 2;
        Parent = Inner;
    });

    local CloseButton = Library:CreateLabel({
        Active = true;
        Position = UDim2.new(1, -24, 0, 3);
        Size = UDim2.fromOffset(20, 20);
        Text = 'Ã—';
        TextSize = 20;
        ZIndex = 3;
        Parent = Inner;
    });

    CloseButton.TextSize = 18;

    Library:OnHighlight(CloseButton, CloseButton,
        { TextColor3 = 'RiskColor' },
        { TextColor3 = 'FontColor' }
    );

    -- Same two-layer frame as the main window's section (outline border, black inset border).
    local BodyOuter = Library:Create('Frame', {
        BackgroundColor3 = Library.BackgroundColor;
        BorderColor3 = Library.OutlineColor;
        Position = UDim2.new(0, 8, 0, 25);
        Size = UDim2.new(1, -16, 1, -33);
        ZIndex = 1;
        Parent = Inner;
    });

    Library:AddToRegistry(BodyOuter, {
        BackgroundColor3 = 'BackgroundColor';
        BorderColor3 = 'OutlineColor';
    });

    local Body = Library:Create('Frame', {
        BackgroundColor3 = Library.BackgroundColor;
        BorderColor3 = Color3.new(0, 0, 0);
        BorderMode = Enum.BorderMode.Inset;
        ClipsDescendants = true;
        Size = UDim2.new(1, 0, 1, 0);
        ZIndex = 1;
        Parent = BodyOuter;
    });

    Library:AddToRegistry(Body, { BackgroundColor3 = 'BackgroundColor'; });

    Library:MakeDraggable(Outer, 25);

    Outer.InputBegan:Connect(function(Input)
        if Input.UserInputType == Enum.UserInputType.MouseButton1 and Gui.DisplayOrder ~= Library.TopOrder then
            Gui.DisplayOrder = Library:NextOrder();
        end;
    end);

    Window.Gui = Gui;
    Window.Outer = Outer;
    Window.Inner = Inner;
    Window.Body = Body;

    local ShowTween;
    local RestPosition;

    function Window:SetVisible(State)
        State = (not not State);

        if Window.Destroyed or State == Window.Visible then
            return;
        end;

        Window.Visible = State;
        Window.HideToken = Window.HideToken + 1;

        local Token = Window.HideToken;

        Library.FloatOpenCount = math.max(0, Library.FloatOpenCount + (State and 1 or -1));
        Library:UpdateModal();

        if ShowTween then
            ShowTween:Cancel();
            ShowTween = nil;
        end;

        if RestPosition then
            Outer.Position = RestPosition;
            RestPosition = nil;
        end;

        if State then
            Gui.DisplayOrder = Library:NextOrder();
            Gui.Enabled = true;

            Window:Fit();

            RestPosition = Outer.Position;
            Outer.Position = RestPosition + UDim2.fromOffset(0, 8);

            local Tween = TweenService:Create(Outer, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = RestPosition });
            ShowTween = Tween;

            Tween.Completed:Connect(function()
                if ShowTween == Tween then
                    ShowTween = nil;
                    RestPosition = nil;
                end;
            end);

            Tween:Play();
        else
            Library:CloseOpenedFramesIn(Gui);

            -- slide down a little, then switch the gui off once the slide is done
            local Rest = Outer.Position;
            RestPosition = Rest;

            local Tween = TweenService:Create(Outer, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = Rest + UDim2.fromOffset(0, 8) });
            ShowTween = Tween;
            Tween:Play();

            task.delay(0.1, function()
                if Window.HideToken == Token and not Window.Destroyed then
                    if ShowTween == Tween then
                        ShowTween = nil;
                    end;

                    if RestPosition == Rest then
                        Outer.Position = Rest;
                        RestPosition = nil;
                    end;

                    Gui.Enabled = false;
                end;
            end);
        end;

        if Window.OnVisibilityChanged then
            Library:SafeCallback(Window.OnVisibilityChanged, State);
        end;
    end;

    function Window:Show() Window:SetVisible(true); end;
    function Window:Hide() Window:SetVisible(false); end;
    function Window:Toggle() Window:SetVisible(not Window.Visible); end;

    function Window:SetTitle(Title)
        TitleLabel.Text = Title;
    end;

    function Window:Destroy()
        if Window.Destroyed then
            return;
        end;

        if Window.Visible then
            Window.Visible = false;
            Library.FloatOpenCount = math.max(0, Library.FloatOpenCount - 1);
            Library:UpdateModal();
        end;

        Window.Destroyed = true;

        local Idx = table.find(Library.FloatingWindows, Window);

        if Idx then
            table.remove(Library.FloatingWindows, Idx);
        end;

        Gui:Destroy();

        for _, Connection in next, Window.Connections do
            Connection:Disconnect();
        end;
    end;

    CloseButton.InputBegan:Connect(function(Input)
        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
            Window:Hide();
        end;
    end);

    -- Groupboxes: same widgets as the main menu, stacked in one scrolling column.
    local Scroll;

    -- AutoSize windows are exactly as tall as their groupboxes (title row 25 + frame margins 22 = 47 around the content).
    function Window:Fit()
        if (not Window.AutoSize) or Window.Destroyed or (not Scroll) then
            return;
        end;

        local Content, Count = 0, 0;

        for _, Element in next, Scroll:GetChildren() do
            if Element:IsA('GuiObject') and Element.Visible then
                Content = Content + Element.Size.Y.Offset;
                Count = Count + 1;
            end;
        end;

        Content = Content + math.max(0, Count - 1) * 8;

        local Wanted = Content + 47;
        Scroll.ScrollBarThickness = (Wanted > Window.MaxHeight) and 3 or 0;
        Wanted = math.clamp(Wanted, 60, Window.MaxHeight);

        local Target = UDim2.new(Config.Size.X.Scale, Config.Size.X.Offset, 0, Wanted);

        if Outer.Size == Target then
            return;
        end;

        if Window.Visible then
            Library:Tween(Outer, { Size = Target; });
        else
            Outer.Size = Target;
        end;
    end;

    local function EnsureScroll()
        if Scroll then
            return Scroll;
        end;

        Scroll = Library:Create('ScrollingFrame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            CanvasSize = UDim2.new(0, 0, 0, 0);
            Position = UDim2.new(0, 6, 0, 6);
            Size = UDim2.new(1, -12, 1, -12);
            ScrollBarThickness = 0;
            ScrollBarImageColor3 = Library.AccentColor;
            ZIndex = 2;
            Parent = Body;
        });

        Library:AddToRegistry(Scroll, { ScrollBarImageColor3 = 'AccentColor'; });

        local Layout = Library:Create('UIListLayout', {
            Padding = UDim.new(0, 8);
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            HorizontalAlignment = Enum.HorizontalAlignment.Center;
            Parent = Scroll;
        });

        Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(function()
            Scroll.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y);
        end);

        return Scroll;
    end;

    function Window:AddGroupbox(Name)
        local Groupbox = {};

        local BoxOuter = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 0, 24);
            ZIndex = 2;
            Parent = EnsureScroll();
        });

        Library:AddToRegistry(BoxOuter, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        });

        local BoxInner = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.Black;
            Size = UDim2.new(1, -2, 1, -2);
            Position = UDim2.new(0, 1, 0, 1);
            ZIndex = 4;
            Parent = BoxOuter;
        });

        Library:AddToRegistry(BoxInner, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'Black';
        });

        local Highlight = Library:Create('Frame', {
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Size = UDim2.new(1, 0, 0, 2);
            ZIndex = 5;
            Parent = BoxInner;
        });

        Library:AddToRegistry(Highlight, { BackgroundColor3 = 'AccentColor'; });

        local HeaderLabel = Library:CreateLabel({
            Size = UDim2.new(1, 0, 0, 18);
            Position = UDim2.new(0, 4, 0, 2);
            TextSize = 14;
            Text = Name;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 5;
            Parent = BoxInner;
        });

        Library:StyleHeader(BoxInner, HeaderLabel);

        local Container = Library:Create('Frame', {
            BackgroundTransparency = 1;
            Position = UDim2.new(0, 4, 0, 20);
            Size = UDim2.new(1, -4, 1, -20);
            ZIndex = 1;
            Parent = BoxInner;
        });

        Library:Create('UIListLayout', {
            FillDirection = Enum.FillDirection.Vertical;
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Container;
        });

        function Groupbox:Resize()
            local Size = 0;

            for _, Element in next, Groupbox.Container:GetChildren() do
                if (not Element:IsA('UIListLayout')) and Element.Visible then
                    Size = Size + Element.Size.Y.Offset;
                end;
            end;

            BoxOuter.Size = UDim2.new(1, 0, 0, 20 + Size + 2 + 2);
        end;

        Groupbox.Container = Container;
        setmetatable(Groupbox, BaseGroupbox);

        Groupbox:AddBlank(3);
        Groupbox:Resize();

        local BaseResize = Groupbox.Resize;

        function Groupbox:Resize()
            BaseResize(Groupbox);
            Window:Fit();
        end;

        Groupbox:Resize();

        Window.Groupboxes[Name] = Groupbox;

        return Groupbox;
    end;

    -- Lets addons written for tabs (SaveManager, ThemeManager) build into this window.
    function Window:AddLeftGroupbox(Name) return Window:AddGroupbox(Name); end;
    function Window:AddRightGroupbox(Name) return Window:AddGroupbox(Name); end;
    function Window:AddMiddleGroupbox(Name) return Window:AddGroupbox(Name); end;

    table.insert(Library.FloatingWindows, Window);

    return Window;
end;


-- Build picker. A small floating window with a build dropdown, a Load button, a progress bar and a status line.
-- Config: Title, Subtitle, Builds (array of strings), Default (string), OnLoad(BuildName, Loader).
-- Loader:SetProgress(Fraction, Status), Loader:Fail(Message), Loader:Close(Time).
-- It does not use CreateWindow, so Library:Toggle of the main menu is not touched.
function Library:CreateLoader(Config)
    if type(Config) ~= 'table' then Config = {}; end;

    local Builds = type(Config.Builds) == 'table' and Config.Builds or {};

    assert(#Builds > 0, 'CreateLoader: Builds must be a non-empty array of strings.');

    local Loader = { Busy = false; Closed = false; };

    local Window = Library:CreateFloatingWindow({
        Title = Config.Title or 'Loader';
        Size = UDim2.fromOffset(300, 200);
        Position = UDim2.new(0.5, -150, 0.5, -100);
        AutoSize = true;
    });

    Loader.Window = Window;

    local Glow = Library:CreateGlow(Window.Outer, { Size = 14; Strength = 0.55; Radius = 0; });
    Loader.Glow = Glow;

    local Box = Window:AddGroupbox(Config.Subtitle or 'Select build');

    local DefaultIndex = table.find(Builds, Config.Default) or 1;
    local Idx = '__LoaderBuild_' .. tostring(Library:NextOrder());
    Loader.Idx = Idx;

    Box:AddDropdown(Idx, { Text = 'Build'; Values = Builds; Default = DefaultIndex; });

    local Status = Box:AddLabel('Idle', true);

    local BarBack = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.OutlineColor;
        Size = UDim2.new(1, -4, 0, 8);
        ZIndex = 5;
        Parent = Box.Container;
    });

    Library:AddToRegistry(BarBack, { BackgroundColor3 = 'MainColor'; BorderColor3 = 'OutlineColor'; });

    local BarFill = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Size = UDim2.new(0, 0, 1, 0);
        ZIndex = 6;
        Parent = BarBack;
    });

    Library:AddToRegistry(BarFill, { BackgroundColor3 = 'AccentColor'; });

    Box:AddBlank(5);

    local LoadButton;

    function Loader:GetBuild()
        return Options[Idx] and Options[Idx].Value or Builds[DefaultIndex];
    end;

    function Loader:SetProgress(Fraction, Text)
        Fraction = math.clamp(tonumber(Fraction) or 0, 0, 1);

        Library:Tween(BarFill, { Size = UDim2.new(Fraction, 0, 1, 0); }, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out));

        if type(Text) == 'string' then
            Status:SetText(Text);
        end;
    end;

    function Loader:Fail(Message)
        Loader.Busy = false;
        Library:Tween(BarFill, { Size = UDim2.new(0, 0, 1, 0); });
        Status:SetText('Failed: ' .. tostring(Message));
        Library:Notify('Load failed: ' .. tostring(Message), 6);
    end;

    function Loader:Close(Time)
        if Loader.Closed then
            return;
        end;

        Loader.Closed = true;
        Glow:SetShown(false, Time or 0.25);
        Window:Hide();

        task.delay((Time or 0.25) + 0.2, function()
            Window:Destroy();
        end);
    end;

    LoadButton = Box:AddButton({
        Text = 'Load';
        Func = function()
            if Loader.Busy or Loader.Closed then
                return;
            end;

            Loader.Busy = true;

            local Build = Loader:GetBuild();

            Loader:SetProgress(0.02, 'Starting ' .. tostring(Build) .. '...');

            task.spawn(function()
                local Ok, Err = pcall(Config.OnLoad, Build, Loader);

                if not Ok then
                    Loader:Fail(Err);
                end;
            end);
        end;
        Tooltip = 'Load the selected build';
    });

    Window:Show();
    Glow:SetShown(true, 0.35);

    return Loader;
end;

function Library:CreateWindow(...)
    local Arguments = { ... }
    local Config = { AnchorPoint = Vector2.zero }

    if type(...) == 'table' then
        Config = ...;
    else
        Config.Title = Arguments[1]
        Config.AutoShow = Arguments[2] or false;
    end

    if type(Config.Title) ~= 'string' then Config.Title = 'No title' end
    if type(Config.TabPadding) ~= 'number' then Config.TabPadding = 0 end
    if type(Config.MenuFadeTime) ~= 'number' then Config.MenuFadeTime = 0.2 end

    if typeof(Config.Position) ~= 'UDim2' then Config.Position = UDim2.fromOffset(175, 50) end
    if typeof(Config.Size) ~= 'UDim2' then Config.Size = UDim2.fromOffset(810, 600) end -- 810 = three 248 px columns

    if Config.Center then
        Config.AnchorPoint = Vector2.new(0.5, 0.5)
        Config.Position = UDim2.fromScale(0.5, 0.5)
    end

    local Window = {
        Tabs = {};
    };

    -- Optional footer line under the tab panel. The window grows by its height so the columns keep their size.
    local FooterHeight = (type(Config.Footer) == 'string' and Config.Footer ~= '') and 16 or 0;
    Config.Size = Config.Size + UDim2.fromOffset(0, FooterHeight);

    local Outer = Library:Create('Frame', {
        AnchorPoint = Config.AnchorPoint,
        BackgroundColor3 = Color3.new(0, 0, 0);
        BorderSizePixel = 0;
        Position = Config.Position,
        Size = Config.Size,
        Visible = false;
        ZIndex = 1;
        Parent = ScreenGui;
    });

    Library.MainHolder = Outer;
    Library:MakeDraggable(Outer, 25);

    local Inner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.AccentColor;
        BorderMode = Enum.BorderMode.Inset;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 1;
        Parent = Outer;
    });

    Library:AddToRegistry(Inner, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'AccentColor';
    });

    local WindowLabel = Library:CreateLabel({
        Position = UDim2.new(0, 0, 0, 0);
        Size = UDim2.new(1, 0, 0, 25);
        Text = Config.Title or '';
        TextXAlignment = Enum.TextXAlignment.Center;
        ZIndex = 1;
        Parent = Inner;
    });

    Window.TitleLabel = WindowLabel; -- lets Shell animate the main window title

    local TopLine = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Position = UDim2.fromOffset(1, 1);
        Size = UDim2.new(1, -2, 0, 2);
        ZIndex = 3;
        Parent = Inner;
    });

    Library:Create('UIGradient', {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.85),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 0.85),
        });
        Parent = TopLine;
    });

    Library:AddToRegistry(TopLine, { BackgroundColor3 = 'AccentColor'; });

    local MainSectionOuter = Library:Create('Frame', {
        BackgroundColor3 = Library.BackgroundColor;
        BorderColor3 = Library.OutlineColor;
        Position = UDim2.new(0, 8, 0, 25);
        Size = UDim2.new(1, -16, 1, -33 - FooterHeight);
        ZIndex = 1;
        Parent = Inner;
    });

    if FooterHeight > 0 then
        local Footer = Library:CreateLabel({
            Position = UDim2.new(0, 8, 1, -FooterHeight - 5);
            Size = UDim2.new(1, -16, 0, FooterHeight);
            Text = Config.Footer;
            TextTransparency = 0.4; -- 60% opacity
            TextXAlignment = Enum.TextXAlignment.Center;
            ZIndex = 2;
            Parent = Inner;
        });

        Footer:FindFirstChildOfClass('UIStroke').Transparency = 0.4;
        Window.FooterLabel = Footer;
    end;

    Library:AddToRegistry(MainSectionOuter, {
        BackgroundColor3 = 'BackgroundColor';
        BorderColor3 = 'OutlineColor';
    });

    local MainSectionInner = Library:Create('Frame', {
        BackgroundColor3 = Library.BackgroundColor;
        BorderColor3 = Color3.new(0, 0, 0);
        BorderMode = Enum.BorderMode.Inset;
        Position = UDim2.new(0, 0, 0, 0);
        Size = UDim2.new(1, 0, 1, 0);
        ZIndex = 1;
        Parent = MainSectionOuter;
    });

    Library:AddToRegistry(MainSectionInner, {
        BackgroundColor3 = 'BackgroundColor';
    });

    local TabArea = Library:Create('Frame', {
        BackgroundTransparency = 1;
        Position = UDim2.new(0, 8, 0, 6);
        Size = UDim2.new(1, -16, 0, 24);
        ZIndex = 1;
        Parent = MainSectionInner;
    });

    local TabListLayout = Library:Create('UIListLayout', {
        Padding = UDim.new(0, Config.TabPadding or 4);
        FillDirection = Enum.FillDirection.Horizontal;
        HorizontalAlignment = Enum.HorizontalAlignment.Center;
        VerticalAlignment = Enum.VerticalAlignment.Center;
        SortOrder = Enum.SortOrder.LayoutOrder;
        Parent = TabArea;
    });

    local TabContainer = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.OutlineColor;
        Position = UDim2.new(0, 8, 0, 34);
        Size = UDim2.new(1, -16, 1, -42);
        ZIndex = 2;
        Parent = MainSectionInner;
    });

    Library:AddToRegistry(TabContainer, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'OutlineColor';
    });


    -- soft accent glow around the whole window
    local WindowGlow = Library:CreateGlow(Outer, { Size = 14; Strength = 0.5; Radius = 0; });

    -- line under the tabs, with an accent marker that slides to the selected tab
    local TabLine = Library:Create('Frame', {
        BackgroundColor3 = Library.OutlineColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, 8, 0, 31);
        Size = UDim2.new(1, -16, 0, 1);
        ZIndex = 2;
        Parent = MainSectionInner;
    });

    Library:Create('UIGradient', {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.08, 0),
            NumberSequenceKeypoint.new(0.92, 0),
            NumberSequenceKeypoint.new(1, 1),
        });
        Parent = TabLine;
    });

    Library:AddToRegistry(TabLine, { BackgroundColor3 = 'OutlineColor'; });

    local TabIndicator = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, 8, 0, 31);
        Size = UDim2.new(0, 0, 0, 2);
        ZIndex = 3;
        Parent = MainSectionInner;
    });

    Library:AddToRegistry(TabIndicator, { BackgroundColor3 = 'AccentColor'; });

    -- covers the tab area briefly while a newly selected tab fades in (named Cover so FadeGui leaves it alone)
    local TabCover = Library:Create('Frame', {
        Name = 'Cover';
        BackgroundColor3 = Library.MainColor;
        BackgroundTransparency = 1;
        BorderSizePixel = 0;
        Position = UDim2.new(0, 8, 0, 34);
        Size = UDim2.new(1, -16, 1, -42);
        Visible = false;
        ZIndex = 50;
        Parent = MainSectionInner;
    });

    Library:AddToRegistry(TabCover, { BackgroundColor3 = 'MainColor'; });

    local TabSlide = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);
    local TabCoverTween = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);
    local TabIndicatorTween = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);

    local ActiveTab, ActiveTabButton, SwitchToken = nil, nil, 0;
    local IndicatorX, IndicatorW, IndicatorMotion;

    local function MoveIndicator(Instant)
        if not ActiveTabButton then
            return;
        end;

        local X = ActiveTabButton.AbsolutePosition.X - MainSectionInner.AbsolutePosition.X;
        local W = ActiveTabButton.AbsoluteSize.X;

        if X == IndicatorX and W == IndicatorW then
            return;
        end;

        local First = IndicatorX == nil;
        IndicatorX, IndicatorW = X, W;

        if IndicatorMotion then
            IndicatorMotion:Cancel();
            IndicatorMotion = nil;
        end;

        local Position = UDim2.fromOffset(X, 31);
        local Size = UDim2.fromOffset(W, 2);

        if Instant or First then
            TabIndicator.Position = Position;
            TabIndicator.Size = Size;
        else
            IndicatorMotion = Library:Tween(TabIndicator, { Position = Position; Size = Size; }, TabIndicatorTween);
        end;
    end;

    function Window:SetWindowTitle(Title)
        WindowLabel.Text = Title;
    end;

    function Window:AddTab(Name)
        local Tab = {
            Groupboxes = {};
            Tabboxes = {};
        };

        local TabButtonWidth = Library:GetTextBounds(Name, Library.Font, 16);

        local TabButton = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Library.OutlineColor;
            Size = UDim2.new(0, TabButtonWidth + 14, 0, 22);
            ZIndex = 1;
            Parent = TabArea;
        });

        Library:AddToRegistry(TabButton, {
            BackgroundColor3 = 'BackgroundColor';
            BorderColor3 = 'OutlineColor';
        });


        TabButton:GetPropertyChangedSignal('AbsolutePosition'):Connect(function()
            if ActiveTabButton == TabButton then
                MoveIndicator(true);
            end;
        end);

        TabButton:GetPropertyChangedSignal('AbsoluteSize'):Connect(function()
            if ActiveTabButton == TabButton then
                MoveIndicator(true);
            end;
        end);

        -- equal-width tabs across the whole bar
        local Buttons = {};

        for _, Child in next, TabArea:GetChildren() do
            if Child:IsA('Frame') then
                table.insert(Buttons, Child);
            end;
        end;

        local Gap = TabListLayout.Padding.Offset;

        for _, Button in next, Buttons do
            Button.Size = UDim2.new(1 / #Buttons, -math.ceil(Gap * (#Buttons - 1) / #Buttons), 0, 22);
        end;

        local TabButtonLabel = Library:CreateLabel({
            Position = UDim2.new(0, 0, 0, 0);
            Size = UDim2.new(1, 0, 1, 0);
            Text = Name;
            ZIndex = 1;
            Parent = TabButton;
        });

        local TabFrame = Library:Create('Frame', {
            Name = 'TabFrame',
            BackgroundTransparency = 1;
            Position = UDim2.new(0, 0, 0, 0);
            Size = UDim2.new(1, 0, 1, 0);
            Visible = false;
            ZIndex = 2;
            Parent = TabContainer;
        });

        -- Columns: 1 = left, 2 = right, 3 = middle. The middle one only takes space once something is put in it.
        local ColumnPad = 8;

        local function MakeColumn()
            local Side = Library:Create('ScrollingFrame', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                CanvasSize = UDim2.new(0, 0, 0, 0);
                BottomImage = '';
                TopImage = '';
                ScrollBarThickness = 0;
                ZIndex = 2;
                Parent = TabFrame;
            });

            local Layout = Library:Create('UIListLayout', {
                Padding = UDim.new(0, ColumnPad);
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                HorizontalAlignment = Enum.HorizontalAlignment.Center;
                Parent = Side;
            });

            Layout:GetPropertyChangedSignal('AbsoluteContentSize'):Connect(function()
                Side.CanvasSize = UDim2.fromOffset(0, Layout.AbsoluteContentSize.Y);
            end);

            return Side;
        end;

        local LeftSide, RightSide, MiddleSide = MakeColumn(), MakeColumn(), nil;

        local function ArrangeColumns()
            local Order = MiddleSide and { LeftSide, MiddleSide, RightSide } or { LeftSide, RightSide };
            local Count = #Order;

            -- whole pixels from the window width (34 = borders and margins around the tab area), so every gap matches
            local Width = math.floor((Config.Size.X.Offset - 34 - ColumnPad * (Count + 1)) / Count);

            for Index, Side in ipairs(Order) do
                Side.Position = UDim2.fromOffset(ColumnPad + (Index - 1) * (Width + ColumnPad), ColumnPad);
                Side.Size = UDim2.new(0, Width, 1, -ColumnPad * 2);
            end;
        end;

        ArrangeColumns();

        local function GetColumn(Index)
            if Index == 1 then
                return LeftSide;
            elseif Index == 2 then
                return RightSide;
            end;

            if not MiddleSide then
                MiddleSide = MakeColumn();
                ArrangeColumns();
            end;

            return MiddleSide;
        end;

        function Tab:ShowTab()
            local Switching = ActiveTab ~= nil and ActiveTab ~= Tab and Outer.Visible;

            for _, Other in next, Window.Tabs do
                Other:HideTab();
            end;

            ActiveTab = Tab;
            ActiveTabButton = TabButton;

            Library:Tween(TabButton, { BackgroundColor3 = Library.MainColor; });
            Library.RegistryMap[TabButton].Properties.BackgroundColor3 = 'MainColor';
            TabFrame.Visible = true;

            MoveIndicator(false);

            if Switching then
                SwitchToken = SwitchToken + 1;

                local Token = SwitchToken;

                TabCover.BackgroundTransparency = 0.1;
                TabCover.Visible = true;
                TabFrame.Position = UDim2.fromOffset(0, 5);

                Library:Tween(TabFrame, { Position = UDim2.fromOffset(0, 0); }, TabSlide);

                local Fade = Library:Tween(TabCover, { BackgroundTransparency = 1; }, TabCoverTween);

                Fade.Completed:Connect(function()
                    if Token == SwitchToken then
                        TabCover.Visible = false;
                    end;
                end);
            end;
        end;

        function Tab:HideTab()
            Library:Tween(TabButton, { BackgroundColor3 = Library.BackgroundColor; });
            Library.RegistryMap[TabButton].Properties.BackgroundColor3 = 'BackgroundColor';
            TabFrame.Visible = false;
        end;

        function Tab:SetLayoutOrder(Position)
            TabButton.LayoutOrder = Position;
            TabListLayout:ApplyLayout();
        end;

        function Tab:AddGroupbox(Info)
            local Groupbox = {};

            local BoxOuter = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 0, 507 + 2);
                ZIndex = 2;
                Parent = GetColumn(Info.Side);
            });

            Library:AddToRegistry(BoxOuter, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            local BoxInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Color3.new(0, 0, 0);
                -- BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, -2, 1, -2);
                Position = UDim2.new(0, 1, 0, 1);
                ZIndex = 4;
                Parent = BoxOuter;
            });

            Library:AddToRegistry(BoxInner, {
                BackgroundColor3 = 'BackgroundColor';
            });

            local Highlight = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 0, 2);
                ZIndex = 5;
                Parent = BoxInner;
            });

            Library:AddToRegistry(Highlight, {
                BackgroundColor3 = 'AccentColor';
            });

            local GroupboxLabel = Library:CreateLabel({
                Size = UDim2.new(1, 0, 0, 18);
                Position = UDim2.new(0, 4, 0, 2);
                TextSize = 14;
                Text = Info.Name;
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 5;
                Parent = BoxInner;
            });

            Library:StyleHeader(BoxInner, GroupboxLabel);

            local Container = Library:Create('Frame', {
                BackgroundTransparency = 1;
                Position = UDim2.new(0, 4, 0, 20);
                Size = UDim2.new(1, -4, 1, -20);
                ZIndex = 1;
                Parent = BoxInner;
            });

            Library:Create('UIListLayout', {
                FillDirection = Enum.FillDirection.Vertical;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = Container;
            });

            function Groupbox:Resize()
                local Size = 0;

                for _, Element in next, Groupbox.Container:GetChildren() do
                    if (not Element:IsA('UIListLayout')) and Element.Visible then
                        Size = Size + Element.Size.Y.Offset;
                    end;
                end;

                BoxOuter.Size = UDim2.new(1, 0, 0, 20 + Size + 2 + 2);
            end;

            Groupbox.Container = Container;
            setmetatable(Groupbox, BaseGroupbox);

            Groupbox:AddBlank(3);
            Groupbox:Resize();

            Tab.Groupboxes[Info.Name] = Groupbox;

            return Groupbox;
        end;

        function Tab:AddLeftGroupbox(Name)
            return Tab:AddGroupbox({ Side = 1; Name = Name; });
        end;

        function Tab:AddRightGroupbox(Name)
            return Tab:AddGroupbox({ Side = 2; Name = Name; });
        end;

        function Tab:AddMiddleGroupbox(Name)
            return Tab:AddGroupbox({ Side = 3; Name = Name; });
        end;

        function Tab:AddTabbox(Info)
            local Tabbox = {
                Tabs = {};
            };

            local BoxOuter = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, 0, 0, 0);
                ZIndex = 2;
                Parent = GetColumn(Info.Side);
            });

            Library:AddToRegistry(BoxOuter, {
                BackgroundColor3 = 'BackgroundColor';
                BorderColor3 = 'OutlineColor';
            });

            local BoxInner = Library:Create('Frame', {
                BackgroundColor3 = Library.BackgroundColor;
                BorderColor3 = Color3.new(0, 0, 0);
                -- BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, -2, 1, -2);
                Position = UDim2.new(0, 1, 0, 1);
                ZIndex = 4;
                Parent = BoxOuter;
            });

            Library:AddToRegistry(BoxInner, {
                BackgroundColor3 = 'BackgroundColor';
            });

            local Highlight = Library:Create('Frame', {
                BackgroundColor3 = Library.AccentColor;
                BorderSizePixel = 0;
                Size = UDim2.new(1, 0, 0, 2);
                ZIndex = 10;
                Parent = BoxInner;
            });

            Library:AddToRegistry(Highlight, {
                BackgroundColor3 = 'AccentColor';
            });

            local TabboxButtons = Library:Create('Frame', {
                BackgroundTransparency = 1;
                Position = UDim2.new(0, 0, 0, 1);
                Size = UDim2.new(1, 0, 0, 18);
                ZIndex = 5;
                Parent = BoxInner;
            });

            Library:Create('UIListLayout', {
                FillDirection = Enum.FillDirection.Horizontal;
                HorizontalAlignment = Enum.HorizontalAlignment.Left;
                SortOrder = Enum.SortOrder.LayoutOrder;
                Parent = TabboxButtons;
            });

            function Tabbox:AddTab(Name)
                local Tab = {};

                local Button = Library:Create('Frame', {
                    BackgroundColor3 = Library.MainColor;
                    BorderColor3 = Color3.new(0, 0, 0);
                    Size = UDim2.new(0.5, 0, 1, 0);
                    ZIndex = 6;
                    Parent = TabboxButtons;
                });

                Library:AddToRegistry(Button, {
                    BackgroundColor3 = 'MainColor';
                });

                local ButtonLabel = Library:CreateLabel({
                    Size = UDim2.new(1, 0, 1, 0);
                    TextSize = 14;
                    Text = Name;
                    TextXAlignment = Enum.TextXAlignment.Center;
                    ZIndex = 7;
                    Parent = Button;
                });

                local Block = Library:Create('Frame', {
                    BackgroundColor3 = Library.BackgroundColor;
                    BorderSizePixel = 0;
                    Position = UDim2.new(0, 0, 1, 0);
                    Size = UDim2.new(1, 0, 0, 1);
                    Visible = false;
                    ZIndex = 9;
                    Parent = Button;
                });

                Library:AddToRegistry(Block, {
                    BackgroundColor3 = 'BackgroundColor';
                });

                local Container = Library:Create('Frame', {
                    BackgroundTransparency = 1;
                    Position = UDim2.new(0, 4, 0, 20);
                    Size = UDim2.new(1, -4, 1, -20);
                    ZIndex = 1;
                    Visible = false;
                    Parent = BoxInner;
                });

                Library:Create('UIListLayout', {
                    FillDirection = Enum.FillDirection.Vertical;
                    SortOrder = Enum.SortOrder.LayoutOrder;
                    Parent = Container;
                });

                function Tab:Show()
                    for _, Tab in next, Tabbox.Tabs do
                        Tab:Hide();
                    end;

                    Container.Visible = true;
                    Block.Visible = true;

                    Button.BackgroundColor3 = Library.BackgroundColor;
                    Library.RegistryMap[Button].Properties.BackgroundColor3 = 'BackgroundColor';

                    Tab:Resize();
                end;

                function Tab:Hide()
                    Container.Visible = false;
                    Block.Visible = false;

                    Button.BackgroundColor3 = Library.MainColor;
                    Library.RegistryMap[Button].Properties.BackgroundColor3 = 'MainColor';
                end;

                function Tab:Resize()
                    local TabCount = 0;

                    for _, Tab in next, Tabbox.Tabs do
                        TabCount = TabCount + 1;
                    end;

                    for _, Button in next, TabboxButtons:GetChildren() do
                        if not Button:IsA('UIListLayout') then
                            Button.Size = UDim2.new(1 / TabCount, 0, 1, 0);
                        end;
                    end;

                    if (not Container.Visible) then
                        return;
                    end;

                    local Size = 0;

                    for _, Element in next, Tab.Container:GetChildren() do
                        if (not Element:IsA('UIListLayout')) and Element.Visible then
                            Size = Size + Element.Size.Y.Offset;
                        end;
                    end;

                    BoxOuter.Size = UDim2.new(1, 0, 0, 20 + Size + 2 + 2);
                end;

                Button.InputBegan:Connect(function(Input)
                    if Input.UserInputType == Enum.UserInputType.MouseButton1 and not Library:MouseIsOverOpenedFrame() then
                        Tab:Show();
                        Tab:Resize();
                    end;
                end);

                Tab.Container = Container;
                Tabbox.Tabs[Name] = Tab;

                setmetatable(Tab, BaseGroupbox);

                Tab:AddBlank(3);
                Tab:Resize();

                -- Show first tab (number is 2 cus of the UIListLayout that also sits in that instance)
                if #TabboxButtons:GetChildren() == 2 then
                    Tab:Show();
                end;

                return Tab;
            end;

            Tab.Tabboxes[Info.Name or ''] = Tabbox;

            return Tabbox;
        end;

        function Tab:AddLeftTabbox(Name)
            return Tab:AddTabbox({ Name = Name, Side = 1; });
        end;

        function Tab:AddRightTabbox(Name)
            return Tab:AddTabbox({ Name = Name, Side = 2; });
        end;

        function Tab:AddMiddleTabbox(Name)
            return Tab:AddTabbox({ Name = Name, Side = 3; });
        end;

        TabButton.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Tab:ShowTab();
            end;
        end);

        -- This was the first tab added, so we show it by default.
        if #TabContainer:GetChildren() == 1 then
            Tab:ShowTab();
        end;

        Window.Tabs[Name] = Tab;
        return Tab;
    end;

    Library:GetModalElement();

    -- Clicking anywhere on the main window brings it above the floating windows.
    Outer.InputBegan:Connect(function(Input)
        if Input.UserInputType == Enum.UserInputType.MouseButton1 then
            ScreenGui.DisplayOrder = Library:NextOrder();
        end;
    end);

    local Toggled = false;
    local Fading = false;

    function Library:Toggle()
        if Fading then
            return;
        end;

        local FadeTime = Config.MenuFadeTime;
        Fading = true;
        Toggled = (not Toggled);

        Library.MenuOpen = Toggled;
        Library:UpdateModal();

        for _, Listener in next, Library.MenuListeners do
            task.spawn(Listener, Toggled);
        end;

        if Toggled then
            ScreenGui.DisplayOrder = Library:NextOrder();
            -- A bit scuffed, but if we're going from not toggled -> toggled we want to show the frame immediately so that the fade is visible.
            Outer.Visible = true;

            task.spawn(function()
                -- TODO: add cursor fade?
                local State = InputService.MouseIconEnabled;

                local Cursor = Drawing.new('Triangle');
                Cursor.Thickness = 1;
                Cursor.Filled = true;
                Cursor.Visible = true;

                local CursorOutline = Drawing.new('Triangle');
                CursorOutline.Thickness = 1;
                CursorOutline.Filled = false;
                CursorOutline.Color = Color3.new(0, 0, 0);
                CursorOutline.Visible = true;

                while Toggled and ScreenGui.Parent do
                    InputService.MouseIconEnabled = false;

                    local mPos = InputService:GetMouseLocation();

                    Cursor.Color = Library.AccentColor;

                    Cursor.PointA = Vector2.new(mPos.X, mPos.Y);
                    Cursor.PointB = Vector2.new(mPos.X + 16, mPos.Y + 6);
                    Cursor.PointC = Vector2.new(mPos.X + 6, mPos.Y + 16);

                    CursorOutline.PointA = Cursor.PointA;
                    CursorOutline.PointB = Cursor.PointB;
                    CursorOutline.PointC = Cursor.PointC;

                    RenderStepped:Wait();
                end;

                InputService.MouseIconEnabled = State;

                Cursor:Remove();
                CursorOutline:Remove();
            end);
        end;

        Library:FadeGui(Outer, Toggled, FadeTime);
        WindowGlow:SetShown(Toggled, FadeTime);

        task.wait(FadeTime);

        Outer.Visible = Toggled;

        Fading = false;
    end

    Library:GiveSignal(InputService.InputBegan:Connect(function(Input, Processed)
        if type(Library.ToggleKeybind) == 'table' and Library.ToggleKeybind.Type == 'KeyPicker' then
            if Input.UserInputType == Enum.UserInputType.Keyboard and Input.KeyCode.Name == Library.ToggleKeybind.Value then
                task.spawn(Library.Toggle)
            end
        elseif Input.KeyCode == Enum.KeyCode.RightControl or (Input.KeyCode == Enum.KeyCode.RightShift and (not Processed)) then
            task.spawn(Library.Toggle)
        end
    end))

    if Config.AutoShow then task.spawn(Library.Toggle) end

    Window.Holder = Outer;

    return Window;
end;

local function OnPlayerChange()
    local PlayerList = GetPlayersString();

    for _, Value in next, Options do
        if Value.Type == 'Dropdown' and Value.SpecialType == 'Player' then
            Value:SetValues(PlayerList);
        end;
    end;
end;

Players.PlayerAdded:Connect(OnPlayerChange);
Players.PlayerRemoving:Connect(OnPlayerChange);

getgenv().Library = Library
return Library