-- Shell.lua
-- Taskbar plus four floating windows (ESP preview, config, console, player list) in the original LinoriaLib style.
-- Needs the patched LibraryNew.lua (CreateFloatingWindow, MenuListeners, HudGui).
--
-- local Shell = loadstring(game:HttpGet(Url .. 'Shell.lua'))().Create(Library, {
--     SaveManager = SaveManager,   -- optional
--     ThemeManager = ThemeManager, -- optional
-- })
--
-- Call it after Library:CreateWindow, so the first taskbar icon can toggle the main menu.
--
-- Closing the main menu also hides the taskbar and every floating window (they come back with it).
-- Pass HideWithMenu = false in the config table to keep the taskbar and windows on screen instead.
--
-- Watermark icon (last taskbar button, the arrow beside it opens the element list):
--   Watermark = { Title = 'Moneyhax.net'; Game = 'name override'; Build = 'Project Delta'; Enabled = true; Elements = { FPS = false; }; Takeover = true; }
--   Game defaults to the real experience name (MarketplaceService:GetProductInfo(game.PlaceId).Name), game.Name only if that lookup fails.
--   The arrow beside the icon opens the Watermark panel (element toggles plus 'Animate watermark', which makes the text wave).
--   The ticked elements are joined with ' / ' in the fixed order Title / FPS / Ping / Game / Build, whichever was ticked first.
--   While Takeover is on, Shell owns the watermark text, so outside Library:SetWatermark calls (the example's FPS loop) are ignored.
--   Set Enabled = true if you only call Library:SetWatermarkVisibility after Shell.Create.
-- TaskbarOffset = pixels between the top screen edge and the taskbar (default 10). TaskbarAnimate = false stops the outline turning.
--
-- Appearance (glow, background dim, background blur): pass SettingsTab = <your 'UI Settings' tab> (or SettingsGroupbox = <a groupbox>)
--   and the controls appear there; without either they go into the Config window. Option ids: ShellGlow, ShellGlowAccent,
--   ShellGlowColor, ShellGlowStrength, ShellGlowSize, ShellDim, ShellDimAmount, ShellBlur, ShellBlurSize (SaveManager saves them).
--   GlowTargets = { frame, ... } adds the glow to extra frames, for example the main window's outer frame.
--   Shell.Appearance:AttachGlow(frame, { Radius = 0; }) does the same at runtime.

local Players = game:GetService('Players');
local RunService = game:GetService('RunService');
local TweenService = game:GetService('TweenService');
local InputService = game:GetService('UserInputService');
local LogService = game:GetService('LogService');
local CoreGui = game:GetService('CoreGui');

local LocalPlayer = Players.LocalPlayer;
local ProtectGui = protectgui or (syn and syn.protect_gui) or (function() end);

local Module = {};

Module.DefaultBind = {
    Box = 'ESPBox';
    BoxStyle = 'ESPBoxStyle'; -- dropdown, values 'Box' / 'Corner'
    BoxFill = 'ESPBoxFill';
    BoxColor = 'ESPBoxColor';
    Name = 'ESPName';
    NameColor = 'ESPNameColor';
    Health = 'ESPHealth';
    Distance = 'ESPDistance';
    Tracer = 'ESPTracer';
    TracerColor = 'ESPTracerColor';
    Skeleton = 'ESPSkeleton';
    SkeletonColor = 'ESPSkeletonColor';
    Chams = 'ESPChams';
    ChamsColor = 'ESPChamsColor';
};

function Module.Create(Library, Config)
    assert(type(Library) == 'table' and Library.CreateFloatingWindow, 'Shell.Create: pass the patched LinoriaLib (CreateFloatingWindow is missing).');

    Config = (type(Config) == 'table') and Config or {};

    local Toggles = getgenv().Toggles;
    local Options = getgenv().Options;

    local Shell = {
        Windows = {};
        Buttons = {};
        Connections = {};
        Cleanups = {};
        Destroyed = false;
    };

    local function Track(Connection)
        table.insert(Shell.Connections, Connection);
        return Connection;
    end;

    local function WindowSize(Name, W, H)
        local Sizes = Config.Sizes;
        return (Sizes and Sizes[Name]) or UDim2.fromOffset(W, H);
    end;

    local function WindowPosition(Name, Default)
        local Positions = Config.Positions;
        return (Positions and Positions[Name]) or Default;
    end;

    -- Default layout, as in the reference screenshot: ESP preview left of the main menu with the console under it,
    -- config and player list to the right of the menu, all tops aligned with the menu's top edge.
    -- Placed from the screen centre (the main window is centred), clamped so a window never starts off screen.
    -- Config.MainWindowSize = Vector2 of the main window (default: the main window's own size).
    local Layout = {};

    do
        local Holder = Config.Window and Config.Window.Holder;
        local MainSize = Config.MainWindowSize
            or (Holder and Vector2.new(Holder.Size.X.Offset, Holder.Size.Y.Offset))
            or Vector2.new(810, 600);
        local Gap = Library.SnapGap or 4; -- same gap as the magnet, so the default layout starts docked
        local Camera = workspace.CurrentCamera;
        local Viewport = Camera and Camera.ViewportSize or Vector2.new(1920, 1080);

        if Viewport.X < 100 then
            Viewport = Vector2.new(1920, 1080);
        end;

        local function SizeXY(Name, W, H)
            local Size = WindowSize(Name, W, H);
            return (Size.X.Offset > 0) and Size.X.Offset or W, (Size.Y.Offset > 0) and Size.Y.Offset or H;
        end;

        local function At(DX, DY, W, FromTop)
            local X = math.clamp(Viewport.X / 2 + DX, 0, math.max(0, Viewport.X - W));
            return UDim2.new(0, X, FromTop and 0 or 0.5, DY);
        end;

        local EspW, EspH = SizeXY('ESPPreview', 300, 380);
        local ConsoleW = SizeXY('Console', 460, 300);
        local ConfigW = SizeXY('Config', 278, 440);
        local PlayersW = SizeXY('PlayerList', 340, 400);

        local HalfW, Top = MainSize.X / 2, -MainSize.Y / 2;

        Layout.At = At;
        Layout.ESPPreview = At(-HalfW - Gap - EspW, Top, EspW);
        Layout.Console = At(-HalfW - Gap - ConsoleW, Top + EspH + Gap, ConsoleW);
        Layout.Config = At(HalfW + Gap, Top, ConfigW);
        -- beside the config window when the screen is wide enough, otherwise under it
        local _, ConfigH = SizeXY('Config', 278, 440);
        if Viewport.X / 2 + HalfW + Gap + ConfigW + Gap + PlayersW <= Viewport.X then
            Layout.PlayerList = At(HalfW + Gap + ConfigW + Gap, Top, PlayersW);
        else
            Layout.PlayerList = At(HalfW + Gap, Top + ConfigH + Gap, PlayersW);
            Layout.PlayersUnderConfig = true;
        end;
    end;

    local FriendColor = Color3.fromRGB(94, 224, 150);
    local WarnColor = Color3.fromRGB(255, 196, 87);
    local DimText = Color3.fromRGB(130, 134, 150);

    -- < Small styled controls shared by the windows >

    local function MakeButton(Parent, Text, Size, Position, Callback)
        local Outer = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Position = Position;
            Size = Size;
            ZIndex = 5;
            Parent = Parent;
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
            Text = Text;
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

        Library:AddToRegistry(Outer, { BorderColor3 = 'Black'; });

        Library:AddToRegistry(Inner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:OnHighlight(Outer, Outer,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        Outer.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Library:SafeCallback(Callback);
            end;
        end);

        return Outer, Label;
    end;

    local function MakeTextBox(Parent, Placeholder, Size, Position)
        local Outer = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BorderColor3 = Color3.new(0, 0, 0);
            Position = Position;
            Size = Size;
            ZIndex = 5;
            Parent = Parent;
        });

        local Inner = Library:Create('Frame', {
            BackgroundColor3 = Library.MainColor;
            BorderColor3 = Library.OutlineColor;
            BorderMode = Enum.BorderMode.Inset;
            Size = UDim2.new(1, 0, 1, 0);
            ZIndex = 6;
            Parent = Outer;
        });

        Library:Create('UIGradient', {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 212))
            });
            Rotation = 90;
            Parent = Inner;
        });

        local Box = Library:Create('TextBox', {
            BackgroundTransparency = 1;
            ClearTextOnFocus = false;
            Font = Library.Font;
            PlaceholderColor3 = Color3.fromRGB(190, 190, 190);
            PlaceholderText = Placeholder;
            Position = UDim2.fromOffset(5, 0);
            Size = UDim2.new(1, -10, 1, 0);
            Text = '';
            TextColor3 = Library.FontColor;
            TextSize = 14;
            TextXAlignment = Enum.TextXAlignment.Left;
            ZIndex = 7;
            Parent = Inner;
        });

        Library:ApplyTextStroke(Box);

        Library:AddToRegistry(Outer, { BorderColor3 = 'Black'; });

        Library:AddToRegistry(Inner, {
            BackgroundColor3 = 'MainColor';
            BorderColor3 = 'OutlineColor';
        });

        Library:AddToRegistry(Box, { TextColor3 = 'FontColor'; });

        Library:OnHighlight(Outer, Outer,
            { BorderColor3 = 'AccentColor' },
            { BorderColor3 = 'Black' }
        );

        return Box, Outer;
    end;

    local function MakeScroll(Parent, Position, Size)
        local Scroll = Library:Create('ScrollingFrame', {
            AutomaticCanvasSize = Enum.AutomaticSize.Y;
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            CanvasSize = UDim2.new(0, 0, 0, 0);
            Position = Position;
            ScrollBarImageColor3 = Library.AccentColor;
            ScrollBarThickness = 3;
            Size = Size;
            TopImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png';
            BottomImage = 'rbxasset://textures/ui/Scroll/scroll-middle.png';
            ZIndex = 3;
            Parent = Parent;
        });

        Library:AddToRegistry(Scroll, { ScrollBarImageColor3 = 'AccentColor'; });

        return Scroll;
    end;

    -- < Console >

    local Console;

    local function BuildConsole()
        local Window = Library:CreateFloatingWindow({
            Title = 'Console';
            Id = 'Console';
            Size = WindowSize('Console', 460, 300);
            Position = WindowPosition('Console', Layout.Console);
        });

        local Body = Window.Body;
        local Scroll = MakeScroll(Body, UDim2.new(0, 6, 0, 6), UDim2.new(1, -12, 1, -42));

        Library:Create('UIListLayout', {
            Padding = UDim.new(0, 1);
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Scroll;
        });

        local Box = MakeTextBox(Body, '> command (type help)', UDim2.new(1, -12, 0, 24), UDim2.new(0, 6, 1, -30));

        Console = {
            Window = Window;
            Lines = {};
            Commands = {};
            History = {};
            HistoryIndex = 1;
            MaxLines = 400;
            Count = 0;
        };

        local function ColorFor(Level)
            if Level == 'warn' then return WarnColor; end;
            if Level == 'error' then return Library.RiskColor; end;
            if Level == 'success' then return FriendColor; end;
            if Level == 'input' then return Library.AccentColor; end;
            return Library.FontColor;
        end;

        function Console:Log(Text, Level)
            Console.Count = Console.Count + 1;

            local WasAtBottom = Scroll.CanvasPosition.Y >= (Scroll.AbsoluteCanvasSize.Y - Scroll.AbsoluteWindowSize.Y - 30);

            local Line = Library:Create('TextLabel', {
                AutomaticSize = Enum.AutomaticSize.Y;
                BackgroundTransparency = 1;
                Font = Enum.Font.Code;
                LayoutOrder = Console.Count;
                Size = UDim2.new(1, -6, 0, 0);
                Text = os.date('[%H:%M:%S] ') .. tostring(Text);
                TextColor3 = ColorFor(Level or 'info');
                TextSize = 13;
                TextWrapped = true;
                TextXAlignment = Enum.TextXAlignment.Left;
                TextYAlignment = Enum.TextYAlignment.Top;
                ZIndex = 4;
                Parent = Scroll;
            });

            table.insert(Console.Lines, Line);

            if #Console.Lines > Console.MaxLines then
                table.remove(Console.Lines, 1):Destroy();
            end;

            if WasAtBottom then
                task.spawn(function()
                    RunService.Heartbeat:Wait();

                    if Scroll.Parent then
                        Scroll.CanvasPosition = Vector2.new(0, Scroll.AbsoluteCanvasSize.Y);
                    end;
                end);
            end;
        end;

        function Console:Clear()
            for _, Line in next, Console.Lines do
                Line:Destroy();
            end;

            Console.Lines = {};
        end;

        function Console:AddCommand(Name, Callback, Description)
            assert(type(Name) == 'string' and type(Callback) == 'function', 'Console:AddCommand(name, callback, description)');

            Console.Commands[Name:lower()] = { Name = Name; Callback = Callback; Description = Description or ''; };
        end;

        function Console:Run(Raw)
            Raw = tostring(Raw):match('^%s*(.-)%s*$');

            if Raw == '' then
                return;
            end;

            table.insert(Console.History, Raw);
            Console.HistoryIndex = #Console.History + 1;

            Console:Log('> ' .. Raw, 'input');

            local Name, Rest = Raw:match('^(%S+)%s*(.*)$');
            local Command = Console.Commands[Name:lower()];

            if not Command then
                Console:Log('Unknown command: ' .. Name .. ' (type help)', 'error');
                return;
            end;

            local Args = {};

            for Arg in Rest:gmatch('%S+') do
                table.insert(Args, Arg);
            end;

            local Ok, Err = pcall(Command.Callback, Args, Rest);

            if not Ok then
                Console:Log(tostring(Err), 'error');
            end;
        end;

        -- Optional mirror of the Roblox output log.
        local MirrorConnection;

        function Console:SetMirror(State)
            if State and not MirrorConnection then
                MirrorConnection = LogService.MessageOut:Connect(function(Message, Type)
                    local Level = 'info';

                    if Type == Enum.MessageType.MessageWarning then
                        Level = 'warn';
                    elseif Type == Enum.MessageType.MessageError then
                        Level = 'error';
                    end;

                    Console:Log(Message, Level);
                end);
            elseif (not State) and MirrorConnection then
                MirrorConnection:Disconnect();
                MirrorConnection = nil;
            end;
        end;

        table.insert(Shell.Cleanups, function() Console:SetMirror(false); end);

        Console:AddCommand('help', function()
            local Names = {};

            for Key in next, Console.Commands do
                table.insert(Names, Key);
            end;

            table.sort(Names);

            for _, Key in next, Names do
                local Command = Console.Commands[Key];
                Console:Log(Command.Name .. (Command.Description ~= '' and (' - ' .. Command.Description) or ''));
            end;
        end, 'list commands');

        Console:AddCommand('clear', function() Console:Clear(); end, 'clear the console');

        Console:AddCommand('echo', function(_, Rest) Console:Log(Rest); end, 'print text');

        Console:AddCommand('mirror', function(Args)
            local State = (Args[1] or ''):lower();

            if State ~= 'on' and State ~= 'off' then
                Console:Log('usage: mirror on|off', 'warn');
                return;
            end;

            Console:SetMirror(State == 'on');
            Console:Log('Roblox output mirror ' .. State, 'success');
        end, 'mirror the Roblox output log (on/off)');

        Box.FocusLost:Connect(function(Enter)
            if Enter then
                local Text = Box.Text;
                Box.Text = '';
                Console:Run(Text);

                task.defer(function()
                    if Box.Parent then
                        Box:CaptureFocus();
                    end;
                end);
            end;
        end);

        Track(InputService.InputBegan:Connect(function(Input)
            if not Box:IsFocused() then
                return;
            end;

            local History = Console.History;

            if Input.KeyCode == Enum.KeyCode.Up and #History > 0 then
                Console.HistoryIndex = math.max(1, Console.HistoryIndex - 1);
                Box.Text = History[Console.HistoryIndex] or '';
            elseif Input.KeyCode == Enum.KeyCode.Down and #History > 0 then
                Console.HistoryIndex = math.min(#History + 1, Console.HistoryIndex + 1);
                Box.Text = History[Console.HistoryIndex] or '';
            end;
        end));

        Console:Log('Console ready. Type help for commands.', 'success');

        Shell.Windows.Console = Window;
        Shell.Console = Console;

        return Window;
    end;

    -- < ESP preview >

    local function BuildESPPreview()
        local Window = Library:CreateFloatingWindow({
            Title = 'ESP Preview';
            Id = 'ESPPreview';
            Size = WindowSize('ESPPreview', 300, 380);
            Position = WindowPosition('ESPPreview', Layout.ESPPreview);
        });

        local Preview = {
            Window = Window;
            Bind = {};
        };

        for Key, Value in next, Module.DefaultBind do
            Preview.Bind[Key] = Value;
        end;

        if type(Config.ESPBind) == 'table' then
            for Key, Value in next, Config.ESPBind do
                Preview.Bind[Key] = Value;
            end;
        end;

        function Preview:SetBindings(Map)
            for Key, Value in next, Map do
                Preview.Bind[Key] = Value;
            end;
        end;

        -- Pure math, no game state, so it can be checked outside the game.
        -- Pinhole projection into a viewport of ViewSize pixels. FieldOfView is the vertical FOV in degrees,
        -- the camera looks down its own -Z axis. Returns nil for points behind the camera.
        local function ProjectPoint(CameraCFrame, FieldOfView, ViewSize, Point)
            local Rel = CameraCFrame:PointToObjectSpace(Point);
            local Depth = -Rel.Z;

            if Depth <= 0.001 then
                return nil;
            end;

            local TanHalf = math.tan(math.rad(FieldOfView) / 2);
            local NX = Rel.X / (Depth * TanHalf * (ViewSize.X / ViewSize.Y));
            local NY = Rel.Y / (Depth * TanHalf);

            return Vector2.new((NX + 1) / 2 * ViewSize.X, (1 - NY) / 2 * ViewSize.Y);
        end;

        local Stage = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BorderColor3 = Color3.new(0, 0, 0);
            BorderMode = Enum.BorderMode.Inset;
            ClipsDescendants = true;
            Position = UDim2.new(0, 6, 0, 6);
            Size = UDim2.new(1, -12, 1, -12);
            ZIndex = 3;
            Parent = Window.Body;
        });

        Library:AddToRegistry(Stage, { BackgroundColor3 = 'BackgroundColor'; });

        local Viewport = Library:Create('ViewportFrame', {
            BackgroundTransparency = 1;
            Size = UDim2.fromScale(1, 1);
            ZIndex = 4;
            Parent = Stage;
        });

        Viewport.Ambient = Color3.fromRGB(170, 170, 170);
        Viewport.LightColor = Color3.new(1, 1, 1);
        Viewport.LightDirection = Vector3.new(0.3, -0.5, 1);

        local ViewCamera = Instance.new('Camera');
        ViewCamera.FieldOfView = 35;
        ViewCamera.Parent = Viewport;
        Viewport.CurrentCamera = ViewCamera;

        local function AddLine()
            return Library:Create('Frame', {
                AnchorPoint = Vector2.new(0.5, 0.5);
                BorderSizePixel = 0;
                Visible = false;
                ZIndex = 7;
                Parent = Stage;
            });
        end;

        local SkeletonLines = {};

        for Idx = 1, 16 do
            SkeletonLines[Idx] = AddLine();
        end;

        local TracerLine = AddLine();

        local BoxOutline = Library:Create('Frame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Visible = false;
            ZIndex = 6;
            Parent = Stage;
        });

        Library:Create('UIStroke', { Color = Color3.new(0, 0, 0); Thickness = 3; Transparency = 0.3; Parent = BoxOutline; });

        local Box = Library:Create('Frame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Visible = false;
            ZIndex = 7;
            Parent = Stage;
        });

        local BoxStroke = Library:Create('UIStroke', { Thickness = 1; Parent = Box; });

        local Corners = {};

        for Idx = 1, 8 do
            Corners[Idx] = Library:Create('Frame', {
                BorderSizePixel = 0;
                Visible = false;
                ZIndex = 7;
                Parent = Stage;
            });
        end;

        local HealthBack = Library:Create('Frame', {
            BackgroundColor3 = Color3.new(0, 0, 0);
            BackgroundTransparency = 0.25;
            BorderSizePixel = 0;
            Visible = false;
            ZIndex = 7;
            Parent = Stage;
        });

        local HealthFill = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0, 1);
            BorderSizePixel = 0;
            Position = UDim2.new(0, 1, 1, -1);
            ZIndex = 8;
            Parent = HealthBack;
        });

        local function AddText(Text)
            local Label = Library:Create('TextLabel', {
                BackgroundTransparency = 1;
                Font = Library.Font;
                Text = Text;
                TextSize = 14;
                TextStrokeTransparency = 1;
                Visible = false;
                ZIndex = 8;
                Parent = Stage;
            });

            Library:ApplyTextStroke(Label);

            return Label;
        end;

        local NameLabel = AddText('PlayerName');
        local DistanceLabel = AddText('142 studs');

        local Hint = Library:Create('TextLabel', {
            BackgroundTransparency = 1;
            Font = Library.Font;
            Position = UDim2.new(0, 10, 1, -44);
            Size = UDim2.new(1, -20, 0, 40);
            Text = 'No ESP options found. Create toggles named ESPBox, ESPName, ... or call Shell.ESPPreview:SetBindings({...}).';
            TextColor3 = DimText;
            TextSize = 12;
            TextWrapped = true;
            Visible = false;
            ZIndex = 8;
            Parent = Stage;
        });

        local StatusLabel = Library:Create('TextLabel', {
            BackgroundTransparency = 1;
            Font = Library.Font;
            Position = UDim2.new(0, 10, 0.5, -20);
            Size = UDim2.new(1, -20, 0, 40);
            Text = 'Loading avatar...';
            TextColor3 = DimText;
            TextSize = 13;
            TextWrapped = true;
            ZIndex = 8;
            Parent = Stage;
        });

        -- Catches the mouse for click-and-hold rotation. Sits above every overlay.
        local Hit = Library:Create('TextButton', {
            AutoButtonColor = false;
            BackgroundTransparency = 1;
            Size = UDim2.fromScale(1, 1);
            Text = '';
            ZIndex = 9;
            Parent = Stage;
        });

        local function SetLine(Line, A, B, Color, Thickness)
            local Delta = B - A;

            Line.Position = UDim2.fromOffset((A.X + B.X) / 2, (A.Y + B.Y) / 2);
            Line.Size = UDim2.fromOffset(Delta.Magnitude, Thickness);
            Line.Rotation = math.deg(math.atan2(Delta.Y, Delta.X));
            Line.BackgroundColor3 = Color;
            Line.Visible = true;
        end;

        -- < Avatar >
        -- The model is a clone of your own character (falls back to Players:CreateHumanoidModelFromUserId).
        -- Its root sits at the origin and the camera orbits nothing: the model itself turns around the Y axis.
        local AutoSpeed = math.rad(40);       -- radians per second while not holding the mouse
        local DragSensitivity = 0.014;        -- radians per pixel of horizontal mouse movement
        local BoxAspect = 0.6;                -- preview box width / height, preview geometry only
        local ReloadDelay = 3;                -- seconds between failed avatar loads

        local R15Pairs = {
            { 'Head', 'UpperTorso' }, { 'UpperTorso', 'LowerTorso' },
            { 'UpperTorso', 'LeftUpperArm' }, { 'LeftUpperArm', 'LeftLowerArm' }, { 'LeftLowerArm', 'LeftHand' },
            { 'UpperTorso', 'RightUpperArm' }, { 'RightUpperArm', 'RightLowerArm' }, { 'RightLowerArm', 'RightHand' },
            { 'LowerTorso', 'LeftUpperLeg' }, { 'LeftUpperLeg', 'LeftLowerLeg' }, { 'LeftLowerLeg', 'LeftFoot' },
            { 'LowerTorso', 'RightUpperLeg' }, { 'RightUpperLeg', 'RightLowerLeg' }, { 'RightLowerLeg', 'RightFoot' },
        };

        local R6Pairs = {
            { 'Head', 'Torso' }, { 'Torso', 'Left Arm' }, { 'Torso', 'Right Arm' },
            { 'Torso', 'Left Leg' }, { 'Torso', 'Right Leg' },
        };

        local DropClasses = {
            'BaseScript', 'Sound', 'BillboardGui', 'SurfaceGui', 'ForceField', 'Highlight',
            'ParticleEmitter', 'Trail', 'Beam', 'Fire', 'Smoke', 'Sparkles', 'Light',
        };

        local Avatar = nil;
        local AvatarHeight, AvatarCenterY = 0, 0;
        local PoseEntries = {};              -- { clone part, real part } pairs copied every frame
        local RealRoot, RealHumanoid = nil, nil;
        local LastLoad = 0;
        local SkeletonPairs = {};
        local Originals = {};
        local ChamsKey = nil;
        local StatusText = 'Loading avatar...';
        local Angle = 0;
        local Dragging = false;
        local NeedsReload = true;
        local NextTry = 0;

        local function ShouldDrop(Inst)
            for _, ClassName in next, DropClasses do
                if Inst:IsA(ClassName) then
                    return true;
                end;
            end;

            return false;
        end;

        local function RestoreChams()
            for Inst, Saved in next, Originals do
                if Saved.Kind == 'Part' then
                    Inst.Color = Saved.Color;
                    Inst.Material = Saved.Material;
                    Inst.Transparency = Saved.Transparency;

                    if Saved.TextureID ~= nil then
                        Inst.TextureID = Saved.TextureID;
                    end;
                elseif Saved.Kind == 'Decal' then
                    Inst.Transparency = Saved.Transparency;
                elseif Saved.Kind == 'Parent' then
                    Inst.Parent = Saved.Parent;
                end;
            end;

            table.clear(Originals);
            ChamsKey = nil;
        end;

        -- Flat color over the whole body: textures and clothing are hidden until chams are switched off again.
        local function ApplyChams(Color, Transparency)
            if next(Originals) == nil then
                for _, Inst in next, Avatar:GetDescendants() do
                    if Inst:IsA('BasePart') then
                        local Saved = { Kind = 'Part'; Color = Inst.Color; Material = Inst.Material; Transparency = Inst.Transparency; };

                        if Inst:IsA('MeshPart') then
                            Saved.TextureID = Inst.TextureID;
                        end;

                        Originals[Inst] = Saved;
                    elseif Inst:IsA('Decal') then
                        Originals[Inst] = { Kind = 'Decal'; Transparency = Inst.Transparency; };
                    elseif Inst:IsA('Clothing') or Inst:IsA('ShirtGraphic') or Inst:IsA('SurfaceAppearance') then
                        Originals[Inst] = { Kind = 'Parent'; Parent = Inst.Parent; };
                    end;
                end;
            end;

            for Inst, Saved in next, Originals do
                if Saved.Kind == 'Part' then
                    -- the invisible root part stays invisible
                    if Saved.Transparency < 0.99 then
                        Inst.Color = Color;
                        Inst.Material = Enum.Material.SmoothPlastic;
                        Inst.Transparency = math.clamp(Transparency, 0, 0.9);

                        if Saved.TextureID ~= nil then
                            Inst.TextureID = '';
                        end;
                    end;
                elseif Saved.Kind == 'Decal' then
                    Inst.Transparency = 1;
                elseif Saved.Kind == 'Parent' then
                    Inst.Parent = nil;
                end;
            end;
        end;

        local function ClearAvatar()
            table.clear(Originals);
            ChamsKey = nil;
            SkeletonPairs = {};
            PoseEntries = {};
            RealRoot, RealHumanoid = nil, nil;

            if Avatar then
                Avatar:Destroy();
                Avatar = nil;
            end;
        end;

        -- Names every BasePart under Root by its path (name plus index among same-named siblings), so a part of the
        -- clone can be matched with the part of the real character it was copied from.
        local function IndexParts(Root, Out)
            local function Walk(Node, Key)
                local Seen = {};

                for _, Child in next, Node:GetChildren() do
                    local Count = (Seen[Child.Name] or 0) + 1;
                    Seen[Child.Name] = Count;

                    local ChildKey = Key .. '/' .. Child.Name .. '#' .. Count;

                    if Child:IsA('BasePart') then
                        Out[ChildKey] = Child;
                    end;

                    Walk(Child, ChildKey);
                end;
            end;

            Walk(Root, '');
        end;

        -- Copies the real character's pose onto the clone: every part keeps its CFrame relative to the real root,
        -- then the whole figure is turned by Spin. Returns false when there is no live character to follow.
        local function PoseAvatar(Spin)
            if not (RealRoot and RealRoot.Parent and #PoseEntries > 0) then
                return false;
            end;

            local Inverse = RealRoot.CFrame:Inverse();

            for _, Entry in next, PoseEntries do
                local CloneInst, RealInst = Entry[1], Entry[2];

                if CloneInst.Parent and RealInst.Parent then
                    CloneInst.CFrame = Spin * (Inverse * RealInst.CFrame);
                end;
            end;

            return true;
        end;

        -- Returns true when an avatar is on stage. On failure StatusText says why.
        local function LoadAvatar()
            ClearAvatar();

            local Model, Source = nil, nil;
            local Character = LocalPlayer.Character;

            if Character and Character:FindFirstChild('HumanoidRootPart') and Character:FindFirstChildOfClass('Humanoid') then
                local WasArchivable = Character.Archivable;
                Character.Archivable = true;

                local Ok, Clone = pcall(function()
                    return Character:Clone();
                end);

                Character.Archivable = WasArchivable;

                if Ok and typeof(Clone) == 'Instance' then
                    Model, Source = Clone, 'character clone';
                end;
            end;

            if not Model then
                local Ok, Result = pcall(function()
                    return Players:CreateHumanoidModelFromUserId(LocalPlayer.UserId);
                end);

                if Ok and typeof(Result) == 'Instance' then
                    Model, Source = Result, 'CreateHumanoidModelFromUserId';
                end;
            end;

            if not Model then
                StatusText = 'Avatar unavailable: no character to clone and CreateHumanoidModelFromUserId failed.';
                return false;
            end;

            -- pair every clone part with its real counterpart before anything is removed from the clone
            local Entries, Live = {}, false;

            if Source == 'character clone' then
                local RealParts, CloneParts = {}, {};

                IndexParts(Character, RealParts);
                IndexParts(Model, CloneParts);

                for Key, CloneInst in next, CloneParts do
                    local RealInst = RealParts[Key];

                    if RealInst then
                        table.insert(Entries, { CloneInst, RealInst });
                    end;
                end;

                -- the pose is copied part by part, so the clone's own joints must not move parts around
                if #Entries > 0 then
                    for _, Inst in next, Model:GetDescendants() do
                        if Inst:IsA('JointInstance') or Inst:IsA('WeldConstraint') then
                            Inst:Destroy();
                        end;
                    end;

                    Live = true;
                end;
            end;

            for _, Inst in next, Model:GetDescendants() do
                if ShouldDrop(Inst) then
                    Inst:Destroy();
                elseif Inst:IsA('BasePart') then
                    Inst.Anchored = true;
                    Inst.CanCollide = false;
                end;
            end;

            local Root = Model:FindFirstChild('HumanoidRootPart');

            if not (Root and Root:IsA('BasePart')) then
                Model:Destroy();
                StatusText = 'Avatar unavailable: model has no HumanoidRootPart.';
                return false;
            end;

            local Humanoid = Model:FindFirstChildOfClass('Humanoid');

            if Humanoid then
                Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None;
                Humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff;
            end;

            Model.Parent = Viewport;
            Model.PrimaryPart = Root;
            Model:PivotTo(CFrame.new());

            local BoxCFrame, BoxSize = Model:GetBoundingBox();

            if not (BoxSize.Magnitude == BoxSize.Magnitude and BoxSize.Y > 0.5 and BoxSize.Y < 200) then
                Model:Destroy();
                StatusText = 'Avatar unavailable: implausible model size ' .. tostring(BoxSize) .. '.';
                return false;
            end;

            AvatarHeight = BoxSize.Y;
            AvatarCenterY = BoxCFrame.Position.Y;

            -- Front of a character is its -Z side, so the camera sits on -Z and looks toward +Z.
            local Distance = (AvatarHeight * 0.5 * 1.35) / math.tan(math.rad(ViewCamera.FieldOfView) / 2);
            ViewCamera.CFrame = CFrame.lookAt(Vector3.new(0, AvatarCenterY, -Distance), Vector3.new(0, AvatarCenterY, 0));

            SkeletonPairs = {};

            for _, Pair in next, (Model:FindFirstChild('UpperTorso') and R15Pairs or R6Pairs) do
                local A, B = Model:FindFirstChild(Pair[1]), Model:FindFirstChild(Pair[2]);

                if A and B and A:IsA('BasePart') and B:IsA('BasePart') then
                    table.insert(SkeletonPairs, { A, B });
                end;
            end;

            Avatar = Model;
            StatusText = '';
            LastLoad = os.clock();

            if Live then
                PoseEntries = Entries;
                RealRoot = Character:FindFirstChild('HumanoidRootPart');
                RealHumanoid = Character:FindFirstChildOfClass('Humanoid');
            end;

            if Console then
                Console:Log('ESP preview avatar loaded (' .. Source .. ', ' .. #SkeletonPairs .. ' skeleton segments).', 'success');
            end;

            return true;
        end;

        -- Click and hold turns the avatar with the mouse and stops the automatic spin until the button is released.
        local LastDragX = nil;

        Hit.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Dragging = true;
                LastDragX = Input.Position.X;

                if Window.Gui.DisplayOrder ~= Library.TopOrder then
                    Window.Gui.DisplayOrder = Library:NextOrder();
                end;
            end;
        end);

        Track(InputService.InputEnded:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Dragging = false;
                LastDragX = nil;
            end;
        end));

        Track(InputService.InputChanged:Connect(function(Input)
            if not Dragging then return; end;
            if Input.UserInputType ~= Enum.UserInputType.MouseMovement then return; end;

            local Dx = Input.Position.X - (LastDragX or Input.Position.X);
            LastDragX = Input.Position.X;
            Angle = Angle + Dx * DragSensitivity;
        end));

        -- The avatar is rebuilt (at most every 1.5 s) when the real character gains or loses parts, accessories, tools
        -- or clothing, so equipping something shows up in the preview.
        local RelevantClasses = { 'BasePart', 'Accessory', 'Tool', 'Clothing', 'ShirtGraphic', 'CharacterMesh', 'BodyColors' };
        local CharacterConnections = {};

        local function WatchCharacter(Character)
            for _, Connection in next, CharacterConnections do
                Connection:Disconnect();
            end;

            table.clear(CharacterConnections);

            if not Character then
                return;
            end;

            local function Changed(Inst)
                for _, ClassName in next, RelevantClasses do
                    if Inst:IsA(ClassName) then
                        NeedsReload = true;
                        NextTry = math.max(os.clock() + 0.4, LastLoad + 1.5);
                        return;
                    end;
                end;
            end;

            table.insert(CharacterConnections, Character.DescendantAdded:Connect(Changed));
            table.insert(CharacterConnections, Character.DescendantRemoving:Connect(Changed));
        end;

        Track(LocalPlayer.CharacterAdded:Connect(function(Character)
            NeedsReload = true;
            NextTry = os.clock() + 2;
            WatchCharacter(Character);
        end));

        WatchCharacter(LocalPlayer.Character);

        table.insert(Shell.Cleanups, function()
            for _, Connection in next, CharacterConnections do
                Connection:Disconnect();
            end;

            table.clear(CharacterConnections);
        end);

        table.insert(Shell.Cleanups, function()
            ClearAvatar();
        end);

        local SampleHealth = 0.72;

        function Preview:Refresh()
            local SW, SH = Stage.AbsoluteSize.X, Stage.AbsoluteSize.Y;

            if SW < 80 or SH < 200 then
                return;
            end;

            local Bind = Preview.Bind;

            local function On(Key)
                local Toggle = Toggles[Bind[Key]];
                return Toggle ~= nil and Toggle.Value == true;
            end;

            local function Pick(Key, Default)
                local Option = Options[Bind[Key]];

                if Option and typeof(Option.Value) == 'Color3' then
                    return Option.Value, math.clamp(Option.Transparency or 0, 0, 1);
                end;

                return Default, 0;
            end;

            local AnyBound = false;

            for _, Name in next, Bind do
                if Toggles[Name] or Options[Name] then
                    AnyBound = true;
                    break;
                end;
            end;

            Hint.Visible = not AnyBound;

            local function HideOverlays()
                BoxOutline.Visible = false;
                Box.Visible = false;
                HealthBack.Visible = false;
                NameLabel.Visible = false;
                DistanceLabel.Visible = false;
                TracerLine.Visible = false;

                for _, Corner in next, Corners do
                    Corner.Visible = false;
                end;

                for _, Line in next, SkeletonLines do
                    Line.Visible = false;
                end;
            end;

            local Loaded = Avatar ~= nil and Avatar.Parent ~= nil;

            StatusLabel.Visible = not Loaded;
            StatusLabel.Text = StatusText;

            if not Loaded then
                HideOverlays();
                return;
            end;

            local ViewSize = Vector2.new(SW, SH);
            local CameraCFrame, FieldOfView = ViewCamera.CFrame, ViewCamera.FieldOfView;

            local Top = ProjectPoint(CameraCFrame, FieldOfView, ViewSize, Vector3.new(0, AvatarCenterY + AvatarHeight / 2, 0));
            local Bottom = ProjectPoint(CameraCFrame, FieldOfView, ViewSize, Vector3.new(0, AvatarCenterY - AvatarHeight / 2, 0));

            if not Top or not Bottom then
                HideOverlays();
                return;
            end;

            -- chams
            if On('Chams') then
                local ChamsColor, ChamsTransparency = Pick('ChamsColor', Library.AccentColor);
                local Key = ChamsColor:ToHex() .. ':' .. tostring(ChamsTransparency);

                if Key ~= ChamsKey then
                    ApplyChams(ChamsColor, ChamsTransparency);
                    ChamsKey = Key;
                end;
            elseif ChamsKey ~= nil then
                RestoreChams();
            end;

            -- box (fixed to the standing avatar, so it does not swing while the model turns)
            local Pad = 4;
            local FigHeight = Bottom.Y - Top.Y;
            local BH = FigHeight + Pad * 2;
            local BW = FigHeight * BoxAspect + Pad * 2;
            local BX = Top.X - BW / 2;
            local BY = Top.Y - Pad;

            local BoxColor = Pick('BoxColor', Color3.new(1, 1, 1));
            local BoxOn = On('Box');
            local StyleOption = Options[Bind.BoxStyle];
            local CornerStyle = BoxOn and StyleOption ~= nil and StyleOption.Value == 'Corner';

            BoxOutline.Visible = BoxOn and not CornerStyle;
            Box.Visible = BoxOn and not CornerStyle;

            if Box.Visible then
                local Position = UDim2.fromOffset(BX, BY);
                local Size = UDim2.fromOffset(BW, BH);

                BoxOutline.Position = Position;
                BoxOutline.Size = Size;
                Box.Position = Position;
                Box.Size = Size;
                BoxStroke.Color = BoxColor;

                if On('BoxFill') then
                    Box.BackgroundColor3 = BoxColor;
                    Box.BackgroundTransparency = 0.85;
                else
                    Box.BackgroundTransparency = 1;
                end;
            end;

            local Len, Thick = 14, 2;
            local CornerRects = {
                { BX, BY, Len, Thick }, { BX, BY, Thick, Len },
                { BX + BW - Len, BY, Len, Thick }, { BX + BW - Thick, BY, Thick, Len },
                { BX, BY + BH - Thick, Len, Thick }, { BX, BY + BH - Len, Thick, Len },
                { BX + BW - Len, BY + BH - Thick, Len, Thick }, { BX + BW - Thick, BY + BH - Len, Thick, Len },
            };

            for Idx, Corner in next, Corners do
                Corner.Visible = CornerStyle;

                if CornerStyle then
                    local Rect = CornerRects[Idx];
                    Corner.Position = UDim2.fromOffset(Rect[1], Rect[2]);
                    Corner.Size = UDim2.fromOffset(Rect[3], Rect[4]);
                    Corner.BackgroundColor3 = BoxColor;
                end;
            end;

            -- health bar
            HealthBack.Visible = On('Health');

            if HealthBack.Visible then
                HealthBack.Position = UDim2.fromOffset(BX - 7, BY);
                HealthBack.Size = UDim2.fromOffset(4, BH);
                HealthFill.Size = UDim2.new(1, -2, SampleHealth, -2);
                HealthFill.BackgroundColor3 = Color3.fromRGB(255, 60, 60):Lerp(Color3.fromRGB(70, 230, 110), SampleHealth);
            end;

            -- name and distance
            NameLabel.Visible = On('Name');

            if NameLabel.Visible then
                NameLabel.Position = UDim2.fromOffset(BX + BW / 2 - 70, BY - 17);
                NameLabel.Size = UDim2.fromOffset(140, 14);
                NameLabel.TextColor3 = Pick('NameColor', Color3.new(1, 1, 1));
            end;

            DistanceLabel.Visible = On('Distance');

            if DistanceLabel.Visible then
                DistanceLabel.Position = UDim2.fromOffset(BX + BW / 2 - 70, BY + BH + 3);
                DistanceLabel.Size = UDim2.fromOffset(140, 14);
                DistanceLabel.TextColor3 = Library.FontColor;
            end;

            -- tracer
            if On('Tracer') then
                SetLine(TracerLine, Vector2.new(SW / 2, SH), Vector2.new(BX + BW / 2, BY + BH), (Pick('TracerColor', Color3.new(1, 1, 1))), 1);
            else
                TracerLine.Visible = false;
            end;

            -- skeleton, projected from the real joints so it turns with the avatar
            local SkeletonOn = On('Skeleton');
            local SkeletonColor = Pick('SkeletonColor', Color3.new(1, 1, 1));

            for Idx, Line in next, SkeletonLines do
                local Pair = SkeletonPairs[Idx];
                local A, B;

                if SkeletonOn and Pair and Pair[1].Parent and Pair[2].Parent then
                    A = ProjectPoint(CameraCFrame, FieldOfView, ViewSize, Pair[1].Position);
                    B = ProjectPoint(CameraCFrame, FieldOfView, ViewSize, Pair[2].Position);
                end;

                if A and B then
                    SetLine(Line, A, B, SkeletonColor, 1);
                else
                    Line.Visible = false;
                end;
            end;
        end;

        local WarnedOnce = false;

        Track(RunService.RenderStepped:Connect(function(Delta)
            if not Window.Visible then
                Dragging = false;
                return;
            end;

            if (Avatar == nil or NeedsReload) and os.clock() >= NextTry then
                NextTry = os.clock() + ReloadDelay;
                NeedsReload = false;

                local Ok, Result = pcall(LoadAvatar);

                if not Ok then
                    ClearAvatar();
                    StatusText = 'Avatar unavailable: ' .. tostring(Result);
                end;
            end;

            if Avatar and Avatar.Parent then
                if not Dragging then
                    Angle = Angle + AutoSpeed * Delta;
                end;

                Angle = Angle % (math.pi * 2);

                local Spin = CFrame.Angles(0, Angle, 0);

                -- follows the real character's animation; without one the figure just turns on the spot
                if not PoseAvatar(Spin) then
                    Avatar:PivotTo(Spin);
                end;

                if RealHumanoid and RealHumanoid.Parent and RealHumanoid.MaxHealth > 0 then
                    local Target = math.clamp(RealHumanoid.Health / RealHumanoid.MaxHealth, 0, 1);
                    SampleHealth = SampleHealth + (Target - SampleHealth) * math.min(1, Delta * 12);
                end;
            end;

            local ShownName = (LocalPlayer.DisplayName ~= '') and LocalPlayer.DisplayName or LocalPlayer.Name;

            if NameLabel.Text ~= ShownName then
                NameLabel.Text = ShownName;
            end;

            local Ok, Err = pcall(Preview.Refresh, Preview);

            if not Ok and not WarnedOnce then
                WarnedOnce = true;

                if Console then
                    Console:Log('ESP preview: ' .. tostring(Err), 'error');
                end;
            end;
        end));

        Shell.Windows.ESPPreview = Window;
        Shell.ESPPreview = Preview;

        return Window;
    end;

    -- < Config >

    local function BuildConfig()
        local Window = Library:CreateFloatingWindow({
            Title = 'Config';
            Id = 'Config';
            Size = WindowSize('Config', 278, 440);
            AutoSize = true; -- height follows the groupboxes, no empty space under the last button
            MaxHeight = Config.ConfigMaxHeight or 560;
            Position = WindowPosition('Config', Layout.Config);
        });

        local function Report(Message)
            if Console then
                Console:Log(Message, 'error');
            end;

            Library:Notify(Message, 6);
        end;

        if Config.SaveManager then
            -- BuildConfigSection(tab) is expected to call tab:AddRightGroupbox, which the window provides.
            local Ok, Err = pcall(function()
                Config.SaveManager:BuildConfigSection(Window);
            end);

            if not Ok then
                Report('Config window, SaveManager: ' .. tostring(Err));
            end;
        end;

        if Config.ThemeManager then
            local Ok, Err = pcall(function()
                Config.ThemeManager:ApplyToGroupbox(Window:AddGroupbox('Theme'));
            end);

            if not Ok then
                Report('Config window, ThemeManager: ' .. tostring(Err));
            end;
        end;

        if (not Config.SaveManager) and (not Config.ThemeManager) then
            Window:AddGroupbox('Config'):AddLabel('Pass SaveManager and ThemeManager to Shell.Create to fill this window.', true);
        end;

        Shell.Windows.Config = Window;

        return Window;
    end;

    -- < Player list >

    local function BuildPlayerList()
        local Window = Library:CreateFloatingWindow({
            Title = 'Player List';
            Id = 'PlayerList';
            Size = WindowSize('PlayerList', 340, 400);
            Position = WindowPosition('PlayerList', Layout.PlayerList);
        });

        local Body = Window.Body;

        local PlayerList = {
            Window = Window;
            Friends = {};
            Targets = {};
            Selected = nil;
            OnSelect = nil;
            OnChanged = nil;
        };

        local Rows = {};
        local Filter = '';

        local Search = MakeTextBox(Body, 'Search players', UDim2.new(1, -12, 0, 24), UDim2.fromOffset(6, 6));

        local function Header(Text, Position, Size, Align)
            local Label = Library:CreateLabel({
                Position = Position;
                Size = Size;
                Text = Text;
                TextSize = 12;
                TextTransparency = 0.4;
                TextXAlignment = Align;
                ZIndex = 4;
                Parent = Body;
            });

            return Label;
        end;

        Header('Player', UDim2.fromOffset(18, 34), UDim2.fromOffset(100, 16), Enum.TextXAlignment.Left);
        Header('HP', UDim2.new(1, -112, 0, 34), UDim2.fromOffset(52, 16), Enum.TextXAlignment.Right);
        Header('Dist', UDim2.new(1, -62, 0, 34), UDim2.fromOffset(50, 16), Enum.TextXAlignment.Right);

        local Scroll = MakeScroll(Body, UDim2.new(0, 6, 0, 52), UDim2.new(1, -12, 1, -90));

        Library:Create('UIListLayout', {
            Padding = UDim.new(0, 3);
            SortOrder = Enum.SortOrder.LayoutOrder;
            Parent = Scroll;
        });

        function PlayerList:GetSelected()
            return PlayerList.Selected;
        end;

        function PlayerList:IsFriend(Player)
            return PlayerList.Friends[Player.UserId] == true;
        end;

        function PlayerList:IsTarget(Player)
            return PlayerList.Targets[Player.UserId] == true;
        end;

        local function UpdateRow(Row)
            local Player = Row.Player;

            local Tag = '';
            local Color = Library.FontColor;

            if PlayerList.Friends[Player.UserId] then
                Tag = '[F] ';
                Color = FriendColor;
            elseif PlayerList.Targets[Player.UserId] then
                Tag = '[T] ';
                Color = Library.RiskColor;
            end;

            local Display = Player.Name;

            if Player.DisplayName ~= Player.Name then
                Display = Player.DisplayName .. ' (@' .. Player.Name .. ')';
            end;

            Row.Name.Text = Tag .. Display .. (Player == LocalPlayer and ' (you)' or '');
            Row.Name.TextColor3 = Color;

            local Character = Player.Character;
            local Humanoid = Character and Character:FindFirstChildOfClass('Humanoid');
            Row.Health.Text = Humanoid and tostring(math.floor(Humanoid.Health + 0.5)) or '--';

            local Root = Character and Character:FindFirstChild('HumanoidRootPart');
            local MyCharacter = LocalPlayer.Character;
            local MyRoot = MyCharacter and MyCharacter:FindFirstChild('HumanoidRootPart');

            if Root and MyRoot and Player ~= LocalPlayer then
                Row.Distance.Text = tostring(math.floor((Root.Position - MyRoot.Position).Magnitude));
            else
                Row.Distance.Text = '--';
            end;

            Row.TeamBar.BackgroundColor3 = (Player.Team and Player.TeamColor.Color) or Library.OutlineColor;

            local Selected = (PlayerList.Selected == Player);
            Row.Frame.BorderColor3 = Selected and Library.AccentColor or Library.OutlineColor;

            local Needle = Filter:lower();
            Row.Frame.Visible = (Needle == '')
                or (Player.Name:lower():find(Needle, 1, true) ~= nil)
                or (Player.DisplayName:lower():find(Needle, 1, true) ~= nil);
        end;

        local function Resort()
            local Sorted = {};

            for Player in next, Rows do
                table.insert(Sorted, Player);
            end;

            table.sort(Sorted, function(A, B)
                if A == LocalPlayer then return true; end;
                if B == LocalPlayer then return false; end;

                return A.Name:lower() < B.Name:lower();
            end);

            for Idx, Player in next, Sorted do
                Rows[Player].Frame.LayoutOrder = Idx;
            end;

            Window:SetTitle('Player List (' .. #Sorted .. ')');
        end;

        local function Select(Player)
            PlayerList.Selected = Player;

            for _, Row in next, Rows do
                UpdateRow(Row);
            end;

            Library:SafeCallback(PlayerList.OnSelect, Player);
        end;

        local function AddRow(Player)
            if Rows[Player] then
                return;
            end;

            local Row = { Player = Player; };

            Row.Frame = Library:Create('Frame', {
                BackgroundColor3 = Library.MainColor;
                BorderColor3 = Library.OutlineColor;
                BorderMode = Enum.BorderMode.Inset;
                Size = UDim2.new(1, -6, 0, 26);
                ZIndex = 4;
                Parent = Scroll;
            });

            Library:AddToRegistry(Row.Frame, { BackgroundColor3 = 'MainColor'; });

            Row.TeamBar = Library:Create('Frame', {
                BorderSizePixel = 0;
                Position = UDim2.fromOffset(4, 4);
                Size = UDim2.new(0, 3, 1, -8);
                ZIndex = 5;
                Parent = Row.Frame;
            });


            Row.Name = Library:CreateLabel({
                Position = UDim2.fromOffset(14, 0);
                Size = UDim2.new(1, -134, 1, 0);
                TextSize = 13;
                TextTruncate = Enum.TextTruncate.AtEnd;
                TextXAlignment = Enum.TextXAlignment.Left;
                ZIndex = 5;
                Parent = Row.Frame;
            });

            Row.Health = Library:CreateLabel({
                Position = UDim2.new(1, -112, 0, 0);
                Size = UDim2.fromOffset(52, 26);
                TextSize = 13;
                TextXAlignment = Enum.TextXAlignment.Right;
                ZIndex = 5;
                Parent = Row.Frame;
            });

            Row.Distance = Library:CreateLabel({
                Position = UDim2.new(1, -62, 0, 0);
                Size = UDim2.fromOffset(50, 26);
                TextSize = 13;
                TextXAlignment = Enum.TextXAlignment.Right;
                ZIndex = 5;
                Parent = Row.Frame;
            });

            Row.Frame.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    if PlayerList.Selected == Player then
                        Select(nil); -- clicking the selected row again clears it
                    else
                        Select(Player);
                    end;
                end;
            end);

            Rows[Player] = Row;

            UpdateRow(Row);
            Resort();
        end;

        local function RemoveRow(Player)
            local Row = Rows[Player];

            if not Row then
                return;
            end;

            Row.Frame:Destroy();
            Rows[Player] = nil;

            if PlayerList.Selected == Player then
                PlayerList.Selected = nil;
                Library:SafeCallback(PlayerList.OnSelect, nil);
            end;

            Resort();
        end;

        local function ToggleTag(Set)
            local Player = PlayerList.Selected;

            if not Player then
                Library:Notify('Select a player first.', 2);
                return;
            end;

            if Player == LocalPlayer then
                Library:Notify('You cannot tag yourself.', 2);
                return;
            end;

            if Set[Player.UserId] then
                Set[Player.UserId] = nil;
            else
                -- a player is either a friend or a target
                PlayerList.Friends[Player.UserId] = nil;
                PlayerList.Targets[Player.UserId] = nil;
                Set[Player.UserId] = true;
            end;

            UpdateRow(Rows[Player]);
            Library:SafeCallback(PlayerList.OnChanged, Player);
        end;

        MakeButton(Body, 'Target', UDim2.new(0.3333, -6, 0, 24), UDim2.new(0, 6, 1, -30), function() ToggleTag(PlayerList.Targets); end);
        MakeButton(Body, 'Friend', UDim2.new(0.3333, -6, 0, 24), UDim2.new(0.3333, 3, 1, -30), function() ToggleTag(PlayerList.Friends); end);

        MakeButton(Body, 'Copy name', UDim2.new(0.3333, -6, 0, 24), UDim2.new(0.6666, 0, 1, -30), function()
            local Player = PlayerList.Selected;

            if not Player then
                Library:Notify('Select a player first.', 2);
                return;
            end;

            if setclipboard then
                setclipboard(Player.Name);
                Library:Notify('Copied ' .. Player.Name, 2);
            else
                Library:Notify('setclipboard is not available in this executor.', 3);
            end;
        end);

        Search:GetPropertyChangedSignal('Text'):Connect(function()
            Filter = Search.Text;

            for _, Row in next, Rows do
                UpdateRow(Row);
            end;
        end);

        for _, Player in next, Players:GetPlayers() do
            AddRow(Player);
        end;

        Track(Players.PlayerAdded:Connect(AddRow));
        Track(Players.PlayerRemoving:Connect(RemoveRow));

        local Last = 0;

        Track(RunService.Heartbeat:Connect(function()
            if not Window.Visible then
                return;
            end;

            local Now = os.clock();

            if Now - Last < 0.25 then
                return;
            end;

            Last = Now;

            for _, Row in next, Rows do
                UpdateRow(Row);
            end;
        end));

        Shell.Windows.PlayerList = Window;
        Shell.PlayerList = PlayerList;

        return Window;
    end;

    -- < Windows are created console first so the others can report into it >

    BuildConsole();
    BuildESPPreview();
    BuildConfig();
    BuildPlayerList();

    -- The config window sizes itself to its content, so dock the player list to its real height.
    if Layout.PlayersUnderConfig and not (Config.Positions and Config.Positions.PlayerList) then
        local Above = Shell.Windows.Config.Outer;
        local At = Above.Position;

        Shell.Windows.PlayerList.Outer.Position = UDim2.new(
            At.X.Scale, At.X.Offset,
            At.Y.Scale, At.Y.Offset + Above.Size.Y.Offset + (Library.SnapGap or 4)
        );
    end;

    if Config.LogNotifications ~= false then
        local Original = Library.Notify;

        local function Wrapper(Self, Text, Time)
            pcall(function() Console:Log(Text, 'info'); end);
            return Original(Self, Text, Time);
        end;

        Library.Notify = Wrapper;

        table.insert(Shell.Cleanups, function()
            if Library.Notify == Wrapper then
                Library.Notify = Original;
            end;
        end);
    end;

    -- < Appearance: glow, background dim and blur >
    -- The glow is nested transparent rings whose thin strokes fade outward: no image asset, and it follows square or rounded frames alike.
    -- Shell.Appearance:AttachGlow(frame, { Radius = cornerRadiusInPixels; Boost = strengthFactor; ZIndex = n }) puts it on any other frame.

    local Lighting = game:GetService('Lighting');

    local Appearance = {
        Glow = { Enabled = true; UseAccent = true; Color = Library.AccentColor; Strength = 0.6; Size = 10; };
        Dim = { Enabled = false; Amount = 0.35; };
        Blur = { Enabled = false; Size = 12; };
        MenuOpen = (Library.MenuOpen == true);
        Handles = {};
    };

    local GlowRings, GlowFalloff, GlowPeak = 8, 2, 0.6; -- GlowPeak is the opacity of the innermost ring at 100% strength
    local GlowInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);
    local BackdropInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);

    local function GlowColor()
        if Appearance.Glow.UseAccent then
            return Library.AccentColor;
        end;

        return Appearance.Glow.Color;
    end;

    function Appearance:AttachGlow(Target, Options)
        if typeof(Target) ~= 'Instance' or not Target:IsA('GuiObject') then
            return nil;
        end;

        -- a layout object would treat the rings as list items
        if Target:FindFirstChildWhichIsA('UIGridStyleLayout') then
            return nil;
        end;

        Options = Options or {};

        local Handle = {
            Target = Target;
            Radius = Options.Radius or 0;
            Boost = Options.Boost or 1;
            Shown = true;
            Rings = {};
        };

        for Idx = 1, GlowRings do
            local Frame = Library:Create('Frame', {
                Active = false;
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Name = 'Glow';
                Visible = Appearance.Glow.Enabled;
                ZIndex = Options.ZIndex or Target.ZIndex;
                Parent = Target;
            });


            local Stroke = Library:Create('UIStroke', {
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
                LineJoinMode = Enum.LineJoinMode.Miter;
                Transparency = 1;
                Parent = Frame;
            });

            Handle.Rings[Idx] = { Frame = Frame; Stroke = Stroke; };
        end;

        function Handle:Apply(Info)
            local Settings = Appearance.Glow;
            local Lit = Settings.Enabled and Handle.Shown;
            local Thickness = math.max(Settings.Size, 1) / GlowRings;
            local Peak = GlowPeak * Settings.Strength * Handle.Boost;
            local Color = GlowColor();

            for Idx, Ring in next, Handle.Rings do
                local Offset = (Idx - 1) * Thickness;
                local Opacity = Peak * (1 - (Idx - 0.5) / GlowRings) ^ GlowFalloff;
                local Transparency = Lit and (1 - Opacity) or 1;

                if Settings.Enabled then
                    Ring.Frame.Visible = true;
                end;

                Ring.Frame.Position = UDim2.fromOffset(-Offset, -Offset);
                Ring.Frame.Size = UDim2.new(1, Offset * 2, 1, Offset * 2);
                Ring.Stroke.Thickness = Thickness;
                Ring.Stroke.Color = Color;

                if Info then
                    Library:Tween(Ring.Stroke, { Transparency = Transparency; }, Info);
                else
                    Ring.Stroke.Transparency = Transparency;
                end;
            end;

            if not Settings.Enabled then
                local function Hide()
                    if not Appearance.Glow.Enabled then
                        for _, Ring in next, Handle.Rings do
                            Ring.Frame.Visible = false;
                        end;
                    end;
                end;

                if Info then
                    task.delay(Info.Time, Hide);
                else
                    Hide();
                end;
            end;
        end;

        function Handle:SetShown(State, Info)
            Handle.Shown = (not not State);
            Handle:Apply(Info);
        end;

        function Handle:Destroy()
            Appearance.Handles[Handle] = nil;

            for _, Ring in next, Handle.Rings do
                Ring.Frame:Destroy();
            end;

            Handle.Rings = {};
        end;

        Target.Destroying:Connect(function()
            Appearance.Handles[Handle] = nil;
        end);

        Appearance.Handles[Handle] = true;
        Handle:Apply();

        return Handle;
    end;

    function Appearance:RefreshGlow(Info)
        for Handle in next, Appearance.Handles do
            Handle:Apply(Info);
        end;
    end;

    -- Dim and blur follow the main menu: they fade in when it opens and out when it closes.
    local DimGui = Instance.new('ScreenGui');
    ProtectGui(DimGui);

    DimGui.Name = 'LinoriaDim';
    DimGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling;
    DimGui.ResetOnSpawn = false;
    DimGui.IgnoreGuiInset = true;
    -- one step under the library's own gui, so the menu stays above the dim
    DimGui.DisplayOrder = ((typeof(Library.ScreenGui) == 'Instance') and Library.ScreenGui.DisplayOrder or 0) - 1;
    DimGui.Parent = CoreGui;

    local DimFrame = Library:Create('Frame', {
        Active = false;
        BackgroundColor3 = Color3.new(0, 0, 0);
        BackgroundTransparency = 1;
        BorderSizePixel = 0;
        Size = UDim2.fromScale(1, 1);
        Parent = DimGui;
    });

    local BlurObject = nil;
    local BlurToken = 0;

    function Appearance:ApplyBackdrop(Instant)
        local Open = Appearance.MenuOpen;
        local DimTarget = (Open and Appearance.Dim.Enabled) and (1 - Appearance.Dim.Amount) or 1;
        local BlurTarget = (Open and Appearance.Blur.Enabled) and Appearance.Blur.Size or 0;

        if Instant then
            DimFrame.BackgroundTransparency = DimTarget;
        else
            TweenService:Create(DimFrame, BackdropInfo, { BackgroundTransparency = DimTarget; }):Play();
        end;

        if BlurTarget > 0 and not BlurObject then
            BlurObject = Instance.new('BlurEffect');
            BlurObject.Name = 'LinoriaBlur';
            BlurObject.Size = 0;
            BlurObject.Parent = Lighting;
        end;

        if BlurObject then
            BlurToken = BlurToken + 1;

            local Token = BlurToken;

            if BlurTarget > 0 then
                BlurObject.Enabled = true;
            end;

            if Instant then
                BlurObject.Size = BlurTarget;
            else
                TweenService:Create(BlurObject, BackdropInfo, { Size = BlurTarget; }):Play();
            end;

            if BlurTarget == 0 then
                task.delay(Instant and 0 or BackdropInfo.Time, function()
                    if Token == BlurToken and BlurObject then
                        BlurObject.Enabled = false;
                    end;
                end);
            end;
        end;
    end;

    -- Reads the Toggles and Options the settings controls create, so a loaded config applies through the same path.
    function Appearance:ReadSettings()
        local function Flag(Name, Default)
            local Toggle = Toggles and Toggles[Name];

            if Toggle ~= nil and type(Toggle.Value) == 'boolean' then
                return Toggle.Value;
            end;

            return Default;
        end;

        local function Amount(Name, Default, Min, Max)
            local Option = Options and Options[Name];

            if Option ~= nil and type(Option.Value) == 'number' and Option.Value == Option.Value then
                return math.clamp(Option.Value, Min, Max);
            end;

            return Default;
        end;

        local Glow, Dim, Blur = Appearance.Glow, Appearance.Dim, Appearance.Blur;
        local WasEnabled = Glow.Enabled;

        Glow.Enabled = Flag('ShellGlow', Glow.Enabled);
        Glow.UseAccent = Flag('ShellGlowAccent', Glow.UseAccent);

        local Picked = Options and Options.ShellGlowColor;

        if Picked ~= nil and typeof(Picked.Value) == 'Color3' then
            Glow.Color = Picked.Value;
        end;

        Glow.Strength = Amount('ShellGlowStrength', Glow.Strength * 100, 0, 100) / 100;
        Glow.Size = Amount('ShellGlowSize', Glow.Size, 2, 24);

        Dim.Enabled = Flag('ShellDim', Dim.Enabled);
        Dim.Amount = Amount('ShellDimAmount', Dim.Amount * 100, 0, 90) / 100;

        Blur.Enabled = Flag('ShellBlur', Blur.Enabled);
        Blur.Size = Amount('ShellBlurSize', Blur.Size, 0, 40);

        -- sliders update the rings instantly while dragging, the on/off switch fades
        Appearance:RefreshGlow((WasEnabled ~= Glow.Enabled) and GlowInfo or nil);
        Appearance:ApplyBackdrop();
    end;

    local function OnBackdropMenu(State)
        Appearance.MenuOpen = (State == true);
        Appearance:ApplyBackdrop();
    end;

    if type(Library.MenuListeners) == 'table' then
        table.insert(Library.MenuListeners, OnBackdropMenu);

        table.insert(Shell.Cleanups, function()
            local Idx = table.find(Library.MenuListeners, OnBackdropMenu);

            if Idx then
                table.remove(Library.MenuListeners, Idx);
            end;
        end);
    end;

    table.insert(Shell.Cleanups, function()
        DimGui:Destroy();

        if BlurObject then
            BlurObject:Destroy();
        end;
    end);

    -- glow color follows the accent when a theme change moves it
    do
        local LastAccent = Library.AccentColor;

        Track(RunService.Heartbeat:Connect(function()
            if Library.AccentColor ~= LastAccent then
                LastAccent = Library.AccentColor;

                if Appearance.Glow.UseAccent then
                    Appearance:RefreshGlow();
                end;
            end;
        end));
    end;

    Appearance:ApplyBackdrop(true);

    -- < Taskbar >

    local HideWithMenu = Config.HideWithMenu ~= false;
    local TaskbarUserVisible = true;

    local TaskbarGui = Instance.new('ScreenGui');
    ProtectGui(TaskbarGui);

    TaskbarGui.Name = 'LinoriaTaskbar';
    TaskbarGui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
    TaskbarGui.ResetOnSpawn = false;
    TaskbarGui.DisplayOrder = 10000;
    TaskbarGui.IgnoreGuiInset = true; -- measure from the very top of the screen, not from under Roblox's top bar
    TaskbarGui.Enabled = false;
    TaskbarGui.Parent = CoreGui;

    local ButtonSize, Gap, Pad, DividerGap, ArrowWidth, ArrowGap = 34, 3, 6, 12, 16, 2;
    local BarRadius, ButtonRadius = 0, 0;
    local TopOffset = tonumber(Config.TaskbarOffset) or 10; -- pixels between the top screen edge and the taskbar
    local OutlineTransparency = 0.55;
    local ButtonInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);
    local PressInfo = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);

    -- < Watermark >

    local WatermarkConfig = type(Config.Watermark) == 'table' and Config.Watermark or {};

    -- Pure: joins the ticked elements in the given order and skips empty values, so an unset Build leaves no stray separator.
    local function ComposeWatermark(Order, Ticked, Values, Separator)
        local Parts = {};

        for _, Key in next, Order do
            local Value = Values[Key];

            if Ticked[Key] and Value ~= nil and Value ~= '' then
                table.insert(Parts, Value);
            end;
        end;

        return table.concat(Parts, Separator);
    end;

    local Watermark = {
        Order = { 'Title', 'FPS', 'Ping', 'Game', 'Build' };
        Labels = { Title = 'Title'; FPS = 'FPS'; Ping = 'Ping'; Game = 'Game name'; Build = 'Build'; };
        Separator = ' / ';
        Ticked = { Title = true; FPS = true; Ping = true; Game = true; Build = true; };
        Text = {
            Title = tostring(WatermarkConfig.Title or 'Moneyhax.net');
            Game = tostring(WatermarkConfig.Game or ''); -- filled with the real experience name right after creation
            Build = tostring(WatermarkConfig.Build or '');
        };
        Measured = {}; -- FPS and Ping stay nil until measured, they are shown as '--' and never as 0
        Enabled = false;
        LastText = nil;
        PanelOpen = false;
        Animate = false;
        OnChanged = nil;
        OnElementsChanged = nil;
        Available = type(Library.SetWatermark) == 'function'
            and type(Library.SetWatermarkVisibility) == 'function'
            and Library.Watermark ~= nil;
    };

    if type(WatermarkConfig.Elements) == 'table' then
        for Key, Value in next, WatermarkConfig.Elements do
            if Watermark.Ticked[Key] ~= nil then
                Watermark.Ticked[Key] = (not not Value);
            end;
        end;
    end;

    if Watermark.Available then
        if type(WatermarkConfig.Enabled) == 'boolean' then
            Watermark.Enabled = WatermarkConfig.Enabled;
        else
            Watermark.Enabled = Library.Watermark.Visible == true;
        end;
    end;

    local OriginalSetWatermark = Library.SetWatermark;
    local function BlockedSetWatermark() end;

    if Watermark.Available and WatermarkConfig.Takeover ~= false then
        Library.SetWatermark = BlockedSetWatermark;

        table.insert(Shell.Cleanups, function()
            if Library.SetWatermark == BlockedSetWatermark then
                Library.SetWatermark = OriginalSetWatermark;
            end;
        end);
    end;

    local function WatermarkReport(Message)
        if Console then
            Console:Log(Message, 'error');
        end;
    end;

    function Watermark:Values()
        local Measured = Watermark.Measured;

        return {
            Title = Watermark.Text.Title;
            FPS = Measured.FPS and (math.floor(Measured.FPS + 0.5) .. ' fps') or '-- fps';
            Ping = Measured.Ping and (math.floor(Measured.Ping + 0.5) .. ' ms') or '-- ms';
            Game = Watermark.Text.Game;
            Build = Watermark.Text.Build;
        };
    end;

    function Watermark:Apply()
        if not (Watermark.Available and Watermark.Enabled) then
            return;
        end;

        local Text = ComposeWatermark(Watermark.Order, Watermark.Ticked, Watermark:Values(), Watermark.Separator);

        if Text == '' then
            Watermark.LastText = nil;
            Library:SetWatermarkVisibility(false);
            return;
        end;

        if Text ~= Watermark.LastText then
            OriginalSetWatermark(Library, Text);
            Watermark.LastText = Text;
        end;

        if not Library.Watermark.Visible then
            Library:SetWatermarkVisibility(true);
        end;
    end;

    function Watermark:SetEnabled(State)
        if not Watermark.Available then
            WatermarkReport('Watermark unavailable: the library needs Library.Watermark, Library:SetWatermark and Library:SetWatermarkVisibility.');
            return;
        end;

        Watermark.Enabled = (not not State);
        Watermark.LastText = nil;

        if Watermark.Enabled then
            Watermark:Apply();
        else
            Library:SetWatermarkVisibility(false);
        end;

        if Watermark.OnChanged then
            Watermark.OnChanged(Watermark.Enabled);
        end;
    end;

    function Watermark:Toggle()
        Watermark:SetEnabled(not Watermark.Enabled);
    end;

    function Watermark:SetTicked(Key, State)
        if Watermark.Ticked[Key] == nil then
            WatermarkReport('Watermark: unknown element ' .. tostring(Key));
            return;
        end;

        if Watermark.Ticked[Key] == (not not State) then
            return;
        end;

        Watermark.Ticked[Key] = (not not State);
        Watermark.LastText = nil;
        Watermark:Apply();

        if Watermark.OnElementsChanged then
            Watermark.OnElementsChanged();
        end;
    end;

    -- Key is 'Title', 'Game' or 'Build'
    function Watermark:SetText(Key, Text)
        if Watermark.Text[Key] == nil then
            WatermarkReport('Watermark: SetText key must be Title, Game or Build, got ' .. tostring(Key));
            return;
        end;

        Watermark.Text[Key] = tostring(Text or '');
        Watermark.LastText = nil;
        Watermark:Apply();

        if Watermark.OnElementsChanged then
            Watermark.OnElementsChanged();
        end;
    end;

    -- < Wave text (watermark and window title) >
    -- A TextLabel is one string, so a wave needs one label per character. While a wave is active its source label is hidden
    -- and the letters take over: each one bobs WaveHeight pixels and blends FontColor -> AccentColor on the same sine wave,
    -- which is the gradient sweeping through the text. Letters follow the source label's Text, so nothing else has to notify them.
    -- WaveSpeed is radians per second (the Watermark panel slider) and is shared by every wave.

    local WaveHeight, WaveSpeed, WaveStep = 2, 4, 0.55;
    local WavePhase = 0;
    local Waves = {};
    local GlyphWidths = {};
    local SentinelWidth = nil;

    -- width of one character, measured once and cached (the UI font is fixed-width, so context does not change it)
    local function GlyphWidth(Char)
        local Cached = GlyphWidths[Char];

        if Cached then
            return Cached;
        end;

        SentinelWidth = SentinelWidth or (Library:GetTextBounds('|', Library.Font, 14));

        local Width = (Library:GetTextBounds(Char .. '|', Library.Font, 14)) - SentinelWidth;
        GlyphWidths[Char] = Width;

        return Width;
    end;

    local function DropLetter(Letter)
        if Library.RegistryMap and Library.RegistryMap[Letter.Label] then
            Library:RemoveFromRegistry(Letter.Label);
        end;

        Letter.Label:Destroy();
    end;

    local function NewWave(Source)
        local Wave = { Source = Source; Letters = {}; Container = nil; Active = false; Busy = false; Text = nil; };

        function Wave:Clear()
            for _, Letter in next, Wave.Letters do
                DropLetter(Letter);
            end;

            Wave.Letters = {};
        end;

        function Wave:Destroy()
            Wave:Clear();

            if Wave.Container then
                Wave.Container:Destroy();
                Wave.Container = nil;
            end;

            Source.Visible = true;
        end;

        -- builds or updates the letters in place; the first call for a new character may yield while it is measured.
        -- Letters live in a container sized to the text, placed where the source label draws it (left or centered).
        function Wave:Sync(Text)
            local Host = Source.Parent;

            if not Host then
                return;
            end;

            local Characters = {};

            for Char in string.gmatch(Text, utf8.charpattern) do
                table.insert(Characters, Char);
            end;

            -- glyph widths are measured at Library.FontSize; scale them to the size this label really draws at
            local Scale = Source.TextSize / (Library.FontSize or 14);
            local Offsets, Run = {}, 0;

            for Index, Char in next, Characters do
                Offsets[Index] = Run;
                Run = Run + GlyphWidth(Char) * Scale;
            end;

            if not Wave.Active or Source.Parent == nil then
                return;
            end;

            local Container = Wave.Container;

            if not Container or not Container.Parent then
                Container = Library:Create('Frame', {
                    BackgroundTransparency = 1;
                    BorderSizePixel = 0;
                    ZIndex = Source.ZIndex;
                    Parent = Host;
                });

                Wave.Container = Container;
            end;

            if Source.TextXAlignment == Enum.TextXAlignment.Center then
                Container.AnchorPoint = Vector2.new(0.5, 0);
                Container.Position = UDim2.new(
                    Source.Position.X.Scale + Source.Size.X.Scale / 2, Source.Position.X.Offset + Source.Size.X.Offset / 2,
                    Source.Position.Y.Scale, Source.Position.Y.Offset
                );
            else
                Container.AnchorPoint = Vector2.new(0, 0);
                Container.Position = Source.Position;
            end;

            Container.Size = UDim2.new(0, Run, Source.Size.Y.Scale, Source.Size.Y.Offset);

            for Index, Char in next, Characters do
                local Letter = Wave.Letters[Index];

                if Char == ' ' then
                    if Letter then
                        DropLetter(Letter);
                        Wave.Letters[Index] = nil;
                    end;
                else
                    if not Letter then
                        Letter = {
                            Index = Index;
                            Label = Library:CreateLabel({
                                Size = UDim2.new(0, 24, 1, 0);
                                TextSize = Source.TextSize;
                                TextXAlignment = Enum.TextXAlignment.Left;
                                ZIndex = Source.ZIndex;
                                Parent = Container;
                            });
                        };

                        Wave.Letters[Index] = Letter;
                    end;

                    Letter.Label.Text = Char;
                    Letter.X = Offsets[Index];
                    Letter.Y = 0;
                    Letter.Label.Position = UDim2.fromOffset(Letter.X, Letter.Y);
                end;
            end;

            for Index, Letter in next, Wave.Letters do
                if Index > #Characters then
                    DropLetter(Letter);
                    Wave.Letters[Index] = nil;
                end;
            end;

            Source.Visible = false;
        end;

        function Wave:SetActive(State)
            State = (not not State);

            if Wave.Active == State then
                return;
            end;

            Wave.Active = State;
            Wave.Text = nil; -- forces a sync on the next frame

            if State then
                Waves[Wave] = true;
            else
                Waves[Wave] = nil;
                Wave:Destroy();
            end;
        end;

        return Wave;
    end;

    function Watermark:SetWaveSpeed(Value)
        if type(Value) == 'number' and Value == Value then
            WaveSpeed = math.clamp(Value, 0, 30);
        end;
    end;

    Track(RunService.RenderStepped:Connect(function(DeltaTime)
        if next(Waves) == nil then
            return;
        end;

        -- phase is accumulated, so moving the speed slider changes the pace without making the wave jump
        WavePhase = (WavePhase + DeltaTime * WaveSpeed) % (math.pi * 2000);

        local From, To = Library.FontColor, Library.AccentColor;

        for Wave in next, Waves do
            local Current = Wave.Source.Text;

            if Current ~= Wave.Text and not Wave.Busy then
                Wave.Text = Current;
                Wave.Busy = true;

                local Ok, Err = pcall(Wave.Sync, Wave, Current);

                Wave.Busy = false;

                if not Ok then
                    WatermarkReport('Wave text: ' .. tostring(Err));
                end;
            end;

            for _, Letter in next, Wave.Letters do
                local Phase = math.sin(WavePhase - Letter.Index * WaveStep);

                Letter.Label.Position = UDim2.fromOffset(Letter.X, Letter.Y + math.floor(Phase * WaveHeight + 0.5));
                Letter.Label.TextColor3 = From:Lerp(To, (Phase + 1) / 2);
            end;
        end;
    end));

    local WatermarkWave = Library.WatermarkText and NewWave(Library.WatermarkText) or nil;
    local TitleWave = nil;

    function Watermark:SetAnimate(State)
        Watermark.Animate = (not not State);

        if WatermarkWave then
            WatermarkWave:SetActive(Watermark.Animate);
        end;
    end;

    -- Animates the main window's title. Needs Config.Window (the object returned by Library:CreateWindow) and the
    -- patched library, which exposes the title label as Window.TitleLabel.
    function Shell:SetTitleAnimate(State)
        if not TitleWave then
            local Window = Config.Window;
            local Label = type(Window) == 'table' and Window.TitleLabel or nil;

            if typeof(Label) ~= 'Instance' then
                Console:Log('Animate title: pass Window = <result of Library:CreateWindow> to Shell.Create and use the patched LibraryNew.lua (Window.TitleLabel).', 'warn');
                return false;
            end;

            TitleWave = NewWave(Label);
        end;

        TitleWave:SetActive(State);

        return true;
    end;

    table.insert(Shell.Cleanups, function()
        Watermark.Animate = false;
        Waves = {};

        if WatermarkWave then
            WatermarkWave.Active = false;
            WatermarkWave:Destroy();
        end;

        if TitleWave then
            TitleWave.Active = false;
            TitleWave:Destroy();
        end;
    end);

    -- FPS and ping refresh every UpdateInterval seconds (default 0.1, Watermark = { UpdateInterval = 0.05 } to change it).
    -- FPS is the frames counted in that window, lightly smoothed so the number does not flicker; ping is read from the same
    -- Stats item as before, so it can only move as fast as Roblox refreshes that stat.
    do
        local Interval = math.max(0.016, tonumber(WatermarkConfig.UpdateInterval) or 0.1);
        local FrameCount, WindowStart = 0, os.clock();
        local Smoothed = nil;
        local Applying = false;
        local WarnedOnce = false;

        Track(RunService.RenderStepped:Connect(function()
            FrameCount = FrameCount + 1;

            local Now = os.clock();
            local Elapsed = Now - WindowStart;

            if Elapsed < Interval then
                return;
            end;

            local Instant = FrameCount / Elapsed;
            Smoothed = Smoothed and (Smoothed + (Instant - Smoothed) * 0.3) or Instant;

            Watermark.Measured.FPS = Smoothed;
            FrameCount = 0;
            WindowStart = Now;

            local Ok, Value = pcall(function()
                return game:GetService('Stats').Network.ServerStatsItem['Data Ping']:GetValue();
            end);

            Watermark.Measured.Ping = (Ok and type(Value) == 'number' and Value == Value) and Value or nil;

            -- measuring a new text can yield, so never start a second apply while one is still running
            if Applying then
                return;
            end;

            Applying = true;

            local ApplyOk, Err = pcall(Watermark.Apply, Watermark);

            Applying = false;

            if not ApplyOk and not WarnedOnce then
                WarnedOnce = true;
                WatermarkReport('Watermark: ' .. tostring(Err));
            end;
        end));
    end;

    local Entries = {
        { Name = 'UI'; Tip = 'Menu'; };
        { Name = 'ESP'; Tip = 'ESP preview'; Window = Shell.Windows.ESPPreview; };
        { Name = 'Config'; Tip = 'Config'; Window = Shell.Windows.Config; };
        { Name = 'Console'; Tip = 'Console'; Window = Shell.Windows.Console; };
        { Name = 'Players'; Tip = 'Player list'; Window = Shell.Windows.PlayerList; };
        {
            Name = 'Watermark';
            Tip = 'Watermark';
            Arrow = true;
            Action = function() Watermark:Toggle(); end;
            OnArrow = function() Watermark:TogglePanel(); end;
        };
    };

    local function SlotWidth(Index)
        return ButtonSize + (Entries[Index].Arrow and (ArrowGap + ArrowWidth) or 0);
    end;

    -- the menu button sits apart from the window buttons, with a divider in the gap
    local function SlotX(Index)
        local X = Pad;

        for Idx = 1, Index - 1 do
            X = X + SlotWidth(Idx) + Gap;
        end;

        if Index > 1 then
            X = X + DividerGap;
        end;

        return X;
    end;

    local BarWidth = SlotX(#Entries) + SlotWidth(#Entries) + Pad;
    local BarHeight = Pad * 2 + ButtonSize;

    local ShownPosition = UDim2.new(0.5, 0, 0, TopOffset);
    local HiddenPosition = UDim2.new(0.5, 0, 0, TopOffset - 28);

    local Holder = Library:Create('Frame', {
        AnchorPoint = Vector2.new(0.5, 0);
        BackgroundTransparency = 1;
        Position = HiddenPosition;
        Size = UDim2.fromOffset(BarWidth, BarHeight);
        ZIndex = 1;
        Parent = TaskbarGui;
    });

    -- CanvasGroup so the whole bar fades as one piece, and so everything inside is clipped to the rounded corners
    local Bar = Library:Create('CanvasGroup', {
        BackgroundTransparency = 1;
        BorderSizePixel = 0;
        GroupTransparency = 1;
        Size = UDim2.fromScale(1, 1);
        ZIndex = 2;
        Parent = Holder;
    });


    local BarBack = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderSizePixel = 0;
        Size = UDim2.fromScale(1, 1);
        ZIndex = 3;
        Parent = Bar;
    });

    Library:AddToRegistry(BarBack, { BackgroundColor3 = 'MainColor'; });

    -- thin accent line at the top of the bar
    local BarLine = Library:Create('Frame', {
        BackgroundColor3 = Library.AccentColor;
        BorderSizePixel = 0;
        Size = UDim2.new(1, 0, 0, 1);
        ZIndex = 4;
        Parent = BarBack;
    });

    Library:AddToRegistry(BarLine, { BackgroundColor3 = 'AccentColor'; });

    -- thin accent outline, drawn outside the clipped bar; it fades with the bar and turns slowly
    local Outline = Library:Create('Frame', {
        BackgroundTransparency = 1;
        BorderSizePixel = 0;
        Size = UDim2.fromScale(1, 1);
        ZIndex = 8;
        Parent = Holder;
    });


    local OutlineStroke = Library:Create('UIStroke', {
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
        Color = Color3.new(1, 1, 1);
        Thickness = 1;
        Transparency = 1;
        Parent = Outline;
    });

    local OutlineGradient = Library:Create('UIGradient', {
        Color = Library:GetAccentSequence();
        Parent = OutlineStroke;
    });

    Library:AddToRegistry(OutlineGradient, {
        Color = function() return Library:GetAccentSequence(); end;
    });

    local TaskbarGlow = Appearance:AttachGlow(Holder, { Radius = BarRadius; ZIndex = 1; });

    if TaskbarGlow then
        TaskbarGlow:SetShown(false);
    end;

    if Config.TaskbarAnimate ~= false then
        Track(RunService.RenderStepped:Connect(function()
            if TaskbarGui.Enabled then
                OutlineGradient.Rotation = (os.clock() * 30) % 360;
            end;
        end));
    end;

    local Divider = Library:Create('Frame', {
        AnchorPoint = Vector2.new(0.5, 0.5);
        BackgroundColor3 = Library.OutlineColor;
        BorderSizePixel = 0;
        Position = UDim2.new(0, SlotX(1) + ButtonSize + math.floor((Gap + DividerGap) / 2), 0.5, 0);
        Size = UDim2.fromOffset(1, ButtonSize - 8);
        ZIndex = 4;
        Parent = Bar;
    });

    Library:Create('UIGradient', {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.5, 0.2),
            NumberSequenceKeypoint.new(1, 1),
        });
        Rotation = 90;
        Parent = Divider;
    });

    Library:AddToRegistry(Divider, { BackgroundColor3 = 'OutlineColor'; });

    -- Icons are drawn on a 20x20 canvas from rounded frames, circles and rounded strokes, so they stay smooth at any scale
    -- and need no asset ids. Config.IconImages = { UI = 'rbxassetid://...' } swaps any of them for an image.
    local function IconFill(Canvas, Add, X, Y, W, H, Radius, Transparency)
        local Frame = Library:Create('Frame', {
            BackgroundColor3 = Library.FontColor;
            BackgroundTransparency = Transparency or 0;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(X, Y);
            Size = UDim2.fromOffset(W, H);
            ZIndex = 7;
            Parent = Canvas;
        });

        Add(Frame, 'BackgroundColor3');

        return Frame;
    end;

    local function IconPill(Canvas, Add, X, Y, W, H, Transparency)
        return IconFill(Canvas, Add, X, Y, W, H, math.min(W, H) / 2, Transparency);
    end;

    -- X, Y, W, H is the outer edge of the outline; a UIStroke is drawn outside its frame, so the frame sits Thickness inside it
    local function IconRing(Canvas, Add, X, Y, W, H, Radius, Thickness, Transparency)
        local Frame = Library:Create('Frame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(X + Thickness, Y + Thickness);
            Size = UDim2.fromOffset(W - Thickness * 2, H - Thickness * 2);
            ZIndex = 7;
            Parent = Canvas;
        });


        local Stroke = Library:Create('UIStroke', {
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
            Color = Library.FontColor;
            Thickness = Thickness;
            Transparency = Transparency or 0;
            Parent = Frame;
        });

        Add(Stroke, 'Color');

        return Frame;
    end;

    -- rounded-cap line; the cap centers sit on the two end points
    local function IconLine(Canvas, Add, X1, Y1, X2, Y2, Thickness, Transparency)
        local DX, DY = X2 - X1, Y2 - Y1;

        local Frame = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0.5, 0.5);
            BackgroundColor3 = Library.FontColor;
            BackgroundTransparency = Transparency or 0;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset((X1 + X2) / 2, (Y1 + Y2) / 2);
            Rotation = math.deg(math.atan2(DY, DX));
            Size = UDim2.fromOffset(math.sqrt(DX * DX + DY * DY) + Thickness, Thickness);
            ZIndex = 7;
            Parent = Canvas;
        });

        Add(Frame, 'BackgroundColor3');

        return Frame;
    end;

    -- top half of a rounded block (shoulders)
    local function IconDome(Canvas, Add, X, Y, W, H, Transparency)
        local Clip = Library:Create('Frame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            ClipsDescendants = true;
            Position = UDim2.fromOffset(X, Y);
            Size = UDim2.fromOffset(W, H);
            ZIndex = 7;
            Parent = Canvas;
        });

        return IconFill(Clip, Add, 0, 0, W, H * 2, math.min(W, H * 2) / 2, Transparency);
    end;

    local IconBuilders = {
        UI = function(Canvas, Add)
            IconRing(Canvas, Add, 2, 2, 16, 16, 3, 1.4);
            IconPill(Canvas, Add, 2, 6, 16, 1.4);
            IconPill(Canvas, Add, 5, 9, 1.4, 7);
            IconPill(Canvas, Add, 8.5, 10, 6, 1.3);
            IconPill(Canvas, Add, 8.5, 13, 4, 1.3, 0.5);
        end;

        ESP = function(Canvas, Add)
            IconPill(Canvas, Add, 1, 1, 5, 1.5); IconPill(Canvas, Add, 1, 1, 1.5, 5);
            IconPill(Canvas, Add, 14, 1, 5, 1.5); IconPill(Canvas, Add, 17.5, 1, 1.5, 5);
            IconPill(Canvas, Add, 1, 17.5, 5, 1.5); IconPill(Canvas, Add, 1, 14, 1.5, 5);
            IconPill(Canvas, Add, 14, 17.5, 5, 1.5); IconPill(Canvas, Add, 17.5, 14, 1.5, 5);
            IconFill(Canvas, Add, 8, 5, 4, 3.5, 1.8);
            IconFill(Canvas, Add, 6.5, 9.5, 7, 5, 2);
        end;

        Config = function(Canvas, Add)
            for i = 0, 2 do
                local Y = 4 + i * 5;
                IconPill(Canvas, Add, 3, Y, 14, 1.4);
                IconFill(Canvas, Add, 5 + i * 3, Y - 1.5, 4, 4, 2);
            end;
        end;

        Players = function(Canvas, Add)
            IconFill(Canvas, Add, 7, 2, 6, 6, 3);
            IconDome(Canvas, Add, 3, 10, 14, 7);
        end;

        Watermark = function(Canvas, Add)
            IconRing(Canvas, Add, 1, 5, 18, 10, 4, 1.4);
            IconPill(Canvas, Add, 5, 9, 6, 1.4);
            IconPill(Canvas, Add, 12, 9, 3, 1.4, 0.45);
        end;

        Console = function(Canvas, Add)
            IconRing(Canvas, Add, 1, 2, 18, 16, 3, 1.4);
            IconPill(Canvas, Add, 4, 7, 5, 1.4);
            IconPill(Canvas, Add, 4, 10.5, 8, 1.4);
            IconPill(Canvas, Add, 4, 14, 3, 1.4, 0.5);
        end;
    };

    local function MakeTaskbarButton(Index, Entry, Callback)
        local Button = { Name = Entry.Name; Active = false; Hover = false; Parts = {}; };

        local Frame = Library:Create('Frame', {
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(SlotX(Index), Pad);
            Size = UDim2.fromOffset(ButtonSize, ButtonSize);
            ZIndex = 4;
            Parent = Bar;
        });

        local function BackColor()
            return Button.Active and Library.AccentColor or Library.FontColor;
        end;

        local Back = Library:Create('Frame', {
            BackgroundColor3 = BackColor();
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Size = UDim2.fromScale(1, 1);
            ZIndex = 4;
            Parent = Frame;
        });


        local BackStroke = Library:Create('UIStroke', {
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
            Color = Library.AccentColor;
            Thickness = 1;
            Transparency = 1;
            Parent = Back;
        });

        Library:AddToRegistry(Back, { BackgroundColor3 = BackColor; });
        Library:AddToRegistry(BackStroke, { Color = 'AccentColor'; });

        -- active marker under the icon
        local Indicator = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0.5, 1);
            BackgroundColor3 = Library.AccentColor;
            BorderSizePixel = 0;
            Position = UDim2.new(0.5, 0, 1, -3);
            Size = UDim2.fromOffset(0, 2);
            ZIndex = 6;
            Parent = Frame;
        });

        Library:AddToRegistry(Indicator, { BackgroundColor3 = 'AccentColor'; });

        local Canvas = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0.5, 0.5);
            BackgroundTransparency = 1;
            Position = UDim2.new(0.5, 0, 0.5, -1);
            Size = UDim2.fromOffset(20, 20);
            ZIndex = 6;
            Parent = Frame;
        });

        local Scale = Library:Create('UIScale', { Scale = 1; Parent = Canvas; });

        local function StateColor()
            if Button.Active then
                return Library.AccentColor;
            elseif Button.Hover then
                return Library.FontColor;
            end;

            return Library.FontColor:Lerp(Library.MainColor, 0.35);
        end;

        local function Add(Part, Property)
            table.insert(Button.Parts, { Part, Property });
            Part[Property] = StateColor();
            Library:AddToRegistry(Part, { [Property] = StateColor; });
        end;

        local Image = Config.IconImages and Config.IconImages[Entry.Name];

        if Image then
            Add(Library:Create('ImageLabel', {
                AnchorPoint = Vector2.new(0.5, 0.5);
                BackgroundTransparency = 1;
                Image = Image;
                Position = UDim2.fromScale(0.5, 0.5);
                Size = UDim2.fromOffset(20, 20);
                ZIndex = 7;
                Parent = Canvas;
            }), 'ImageColor3');
        else
            local Builder = IconBuilders[Entry.Name];
            if Builder then
                Builder(Canvas, Add);
            end;
        end;

        local function Refresh()
            Library:Tween(Back, {
                BackgroundColor3 = BackColor();
                BackgroundTransparency = Button.Active and 0.84 or (Button.Hover and 0.92 or 1);
            }, ButtonInfo);

            Library:Tween(BackStroke, { Transparency = Button.Active and 0.6 or 1; }, ButtonInfo);
            Library:Tween(Indicator, { Size = UDim2.fromOffset(Button.Active and 12 or 0, 2); }, ButtonInfo);
            Library:Tween(Scale, { Scale = Button.Hover and 1.1 or 1; }, ButtonInfo);

            for _, Item in next, Button.Parts do
                Library:Tween(Item[1], { [Item[2]] = StateColor(); }, ButtonInfo);
            end;
        end;

        function Button:SetActive(State)
            Button.Active = (not not State);
            Refresh();
        end;

        Frame.MouseEnter:Connect(function()
            Button.Hover = true;
            Refresh();
        end);

        Frame.MouseLeave:Connect(function()
            Button.Hover = false;
            Refresh();
        end);

        Frame.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Library:Tween(Scale, { Scale = 0.86; }, PressInfo);

                task.delay(0.09, function()
                    if Scale.Parent then
                        Library:Tween(Scale, { Scale = Button.Hover and 1.1 or 1; }, ButtonInfo);
                    end;
                end);

                Library:SafeCallback(Callback);
            end;
        end);

        -- split-button arrow: a second small button beside the icon, its chevron turns over while the list is open
        if Entry.Arrow then
            local ArrowFrame = Library:Create('Frame', {
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Position = UDim2.fromOffset(SlotX(Index) + ButtonSize + ArrowGap, Pad);
                Size = UDim2.fromOffset(ArrowWidth, ButtonSize);
                ZIndex = 4;
                Parent = Bar;
            });

            local function ArrowBackColor()
                return Button.ArrowOpen and Library.AccentColor or Library.FontColor;
            end;

            local ArrowBack = Library:Create('Frame', {
                BackgroundColor3 = ArrowBackColor();
                BackgroundTransparency = 1;
                BorderSizePixel = 0;
                Size = UDim2.fromScale(1, 1);
                ZIndex = 4;
                Parent = ArrowFrame;
            });


            local ArrowStroke = Library:Create('UIStroke', {
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
                Color = Library.AccentColor;
                Thickness = 1;
                Transparency = 1;
                Parent = ArrowBack;
            });

            Library:AddToRegistry(ArrowBack, { BackgroundColor3 = ArrowBackColor; });
            Library:AddToRegistry(ArrowStroke, { Color = 'AccentColor'; });

            local ArrowCanvas = Library:Create('Frame', {
                AnchorPoint = Vector2.new(0.5, 0.5);
                BackgroundTransparency = 1;
                Position = UDim2.fromScale(0.5, 0.5);
                Size = UDim2.fromOffset(10, 7);
                ZIndex = 6;
                Parent = ArrowFrame;
            });

            local function ArrowColor()
                if Button.ArrowOpen then
                    return Library.AccentColor;
                elseif Button.ArrowHover then
                    return Library.FontColor;
                end;

                return Library.FontColor:Lerp(Library.MainColor, 0.35);
            end;

            local ArrowParts = {};

            local function AddArrow(Part, Property)
                table.insert(ArrowParts, { Part, Property });
                Part[Property] = ArrowColor();
                Library:AddToRegistry(Part, { [Property] = ArrowColor; });
            end;

            IconLine(ArrowCanvas, AddArrow, 1.5, 1.75, 5, 5.25, 1.6);
            IconLine(ArrowCanvas, AddArrow, 5, 5.25, 8.5, 1.75, 1.6);

            local function ArrowRefresh()
                Library:Tween(ArrowBack, {
                    BackgroundColor3 = ArrowBackColor();
                    BackgroundTransparency = Button.ArrowOpen and 0.84 or (Button.ArrowHover and 0.92 or 1);
                }, ButtonInfo);

                Library:Tween(ArrowStroke, { Transparency = Button.ArrowOpen and 0.6 or 1; }, ButtonInfo);
                Library:Tween(ArrowCanvas, { Rotation = Button.ArrowOpen and 180 or 0; }, ButtonInfo);

                for _, Item in next, ArrowParts do
                    Library:Tween(Item[1], { [Item[2]] = ArrowColor(); }, ButtonInfo);
                end;
            end;

            function Button:SetOpen(State)
                Button.ArrowOpen = (not not State);
                ArrowRefresh();
            end;

            ArrowFrame.MouseEnter:Connect(function()
                Button.ArrowHover = true;
                ArrowRefresh();
            end);

            ArrowFrame.MouseLeave:Connect(function()
                Button.ArrowHover = false;
                ArrowRefresh();
            end);

            ArrowFrame.InputBegan:Connect(function(Input)
                if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                    Library:SafeCallback(Entry.OnArrow);
                end;
            end);

            Library:AddToolTip('Watermark options', ArrowFrame);

            Button.ArrowFrame = ArrowFrame;
        end;

        Library:AddToolTip(Entry.Tip, Frame);

        Button.Frame = Frame;
        Shell.Buttons[Entry.Name] = Button;

        Refresh();

        return Button;
    end;

    local function ToggleMenu()
        if Library.Toggle then
            Library:Toggle();
        else
            Library:Notify('Create the main window (Library:CreateWindow) before using the menu button.', 4);
        end;
    end;

    for Index, Entry in next, Entries do
        local Window = Entry.Window;

        local Button = MakeTaskbarButton(Index, Entry, function()
            if Entry.Action then
                Entry.Action();
            elseif Window then
                Window:Toggle();
            else
                ToggleMenu();
            end;
        end);

        if Window then
            Window.OnVisibilityChanged = function(State)
                Button:SetActive(State);
            end;
        end;

        if Entry.Name == 'Watermark' then
            Watermark.OnChanged = function(State)
                Button:SetActive(State);
            end;

            Button:SetActive(Watermark.Enabled);
        end;
    end;

    -- < Watermark panel >
    -- Opens from the arrow beside the watermark icon, to the right of the taskbar. A normal floating window, so it hides
    -- and returns with the main menu and takes the glow. Element order in the text is always Title / FPS / Ping / Game / Build.

    local PanelWidth = 220;

    local PanelWindow = Library:CreateFloatingWindow({
        Title = 'Watermark';
        Id = 'Watermark';
        Size = WindowSize('Watermark', PanelWidth, 200);
        AutoSize = true;
        Position = WindowPosition('Watermark', Layout.At(BarWidth / 2 + 10, 4, PanelWidth, true));
    });

    local ElementsBox = PanelWindow:AddGroupbox('Watermark elements');
    local ElementToggles = {};
    local PanelSyncing = false;

    for _, Key in next, Watermark.Order do
        local Idx = 'ShellWatermark' .. Key;

        ElementsBox:AddToggle(Idx, {
            Text = Watermark.Labels[Key];
            Default = Watermark.Ticked[Key];
            Callback = function(Value)
                if not PanelSyncing then
                    Watermark:SetTicked(Key, Value);
                end;
            end;
        });

        ElementToggles[Key] = Toggles[Idx];
    end;

    local AnimationBox = PanelWindow:AddGroupbox('Animation');

    AnimationBox:AddToggle('ShellWatermarkAnimate', {
        Text = 'Animate watermark';
        Default = false;
        Callback = function(Value)
            Watermark:SetAnimate(Value);
        end;
    });

    AnimationBox:AddSlider('ShellWatermarkSpeed', {
        Text = 'Wave speed';
        Default = 4;
        Min = 0.5;
        Max = 12;
        Rounding = 1;
        Callback = function(Value)
            Watermark:SetWaveSpeed(Value);
        end;
    });

    local function SyncPanel()
        PanelSyncing = true;

        for Key, Toggle in next, ElementToggles do
            if Toggle and Toggle.Value ~= Watermark.Ticked[Key] then
                Toggle:SetValue(Watermark.Ticked[Key]);
            end;
        end;

        PanelSyncing = false;
    end;

    Shell.Windows.Watermark = PanelWindow;

    PanelWindow.OnVisibilityChanged = function(State)
        Watermark.PanelOpen = State;

        local Button = Shell.Buttons.Watermark;

        if Button and Button.SetOpen then
            Button:SetOpen(State);
        end;
    end;

    function Watermark:SetPanelOpen(State)
        PanelWindow:SetVisible(State);
    end;

    function Watermark:TogglePanel()
        PanelWindow:Toggle();
    end;

    Watermark.OnElementsChanged = SyncPanel;
    SyncPanel();

    Shell.Watermark = Watermark;

    -- game.Name is 'Ugc' in user-generated places, so ask the marketplace for the experience name instead
    if WatermarkConfig.Game == nil then
        task.spawn(function()
            local Ok, Info = pcall(function()
                return game:GetService('MarketplaceService'):GetProductInfo(game.PlaceId);
            end);

            local Name = (Ok and type(Info) == 'table' and type(Info.Name) == 'string' and Info.Name ~= '') and Info.Name or game.Name;

            if not Shell.Destroyed then
                Watermark:SetText('Game', Name);
            end;
        end);
    end;
    Shell.Appearance = Appearance;

    if Watermark.Available then
        Watermark:Apply();
    elseif Console then
        Console:Log('Watermark icon inactive: the library needs Library.Watermark, Library:SetWatermark and Library:SetWatermarkVisibility.', 'warn');
    end;

    -- < Showing and hiding the whole shell >

    local TaskbarInfoIn = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out);
    local TaskbarInfoOut = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In);
    local TaskbarToken = 0;

    local function SetTaskbar(Show, Instant)
        TaskbarToken = TaskbarToken + 1;

        local Token = TaskbarToken;

        local Position = Show and ShownPosition or HiddenPosition;
        local BarFade = Show and 0 or 1;
        local StrokeFade = Show and OutlineTransparency or 1;

        if Show then
            TaskbarGui.Enabled = true;
        end;

        if Instant then
            Holder.Position = Position;
            Bar.GroupTransparency = BarFade;
            OutlineStroke.Transparency = StrokeFade;

            if TaskbarGlow then
                TaskbarGlow:SetShown(Show);
            end;

            if not Show then
                TaskbarGui.Enabled = false;
            end;

            return;
        end;

        local Info = Show and TaskbarInfoIn or TaskbarInfoOut;

        Library:Tween(Holder, { Position = Position; }, Info);
        Library:Tween(Bar, { GroupTransparency = BarFade; }, Info);
        Library:Tween(OutlineStroke, { Transparency = StrokeFade; }, Info);

        if TaskbarGlow then
            TaskbarGlow:SetShown(Show, Info);
        end;

        if not Show then
            task.delay(Info.Time, function()
                if Token == TaskbarToken and not Shell.Destroyed then
                    TaskbarGui.Enabled = false;
                end;
            end);
        end;
    end;

    local Remembered = {};

    -- Closing the main menu takes the taskbar and every open window with it, opening it brings back the same ones.
    local function SyncWithMenu(State, Instant)
        SetTaskbar(State and TaskbarUserVisible, Instant);

        if State then
            for Name, Window in next, Shell.Windows do
                if Remembered[Name] then
                    Window:Show();
                end;
            end;

            Remembered = {};
        else
            for Name, Window in next, Shell.Windows do
                if Window.Visible then
                    Remembered[Name] = true;
                    Window:Hide();
                end;
            end;
        end;
    end;

    local function OnMenuToggled(State)
        Shell.Buttons.UI:SetActive(State);

        if HideWithMenu then
            SyncWithMenu(State, false);
        end;
    end;

    table.insert(Library.MenuListeners, OnMenuToggled);
    Shell.Buttons.UI:SetActive(Library.MenuOpen);

    if HideWithMenu then
        SyncWithMenu(Library.MenuOpen, true);
    else
        SetTaskbar(TaskbarUserVisible, true);
    end;

    -- Optional hotkeys: Config.Hotkeys = { ESP = Enum.KeyCode.F1, Console = Enum.KeyCode.F2, ... }
    if type(Config.Hotkeys) == 'table' then
        Track(InputService.InputBegan:Connect(function(Input, Processed)
            if Processed or Input.UserInputType ~= Enum.UserInputType.Keyboard then
                return;
            end;

            for Name, KeyCode in next, Config.Hotkeys do
                local Button = Shell.Buttons[Name];

                if Button and Input.KeyCode == KeyCode and ((not HideWithMenu) or Library.MenuOpen or Name == 'UI' or Name == 'Watermark') then
                    Library:SafeCallback(function()
                        for _, Entry in next, Entries do
                            if Entry.Name == Name then
                                if Entry.Action then
                                    Entry.Action();
                                elseif Entry.Window then
                                    Entry.Window:Toggle();
                                else
                                    ToggleMenu();
                                end;
                            end;
                        end;
                    end);
                end;
            end;
        end));
    end;

    -- < Appearance settings, glow on the windows >

    local function BuildAppearanceSettings()
        local Group, Where;

        local Ok, Err = pcall(function()
            if Config.SettingsGroupbox then
                Group, Where = Config.SettingsGroupbox, 'SettingsGroupbox';
            elseif Config.SettingsTab and Config.SettingsTab.AddLeftGroupbox then
                Group, Where = Config.SettingsTab:AddLeftGroupbox('Appearance'), 'SettingsTab';
            elseif Shell.Windows.Config then
                Group, Where = Shell.Windows.Config:AddGroupbox('Appearance'), 'Config window';
            end;
        end);

        if not Ok or not Group then
            Console:Log('Appearance controls not built: ' .. tostring(Err or 'no groupbox to put them in'), 'error');
            return;
        end;

        if Where == 'Config window' then
            Console:Log('Appearance controls are in the Config window. Pass SettingsTab or SettingsGroupbox to Shell.Create to put them in UI Settings.', 'warn');
        end;

        local Glow, Dim, Blur = Appearance.Glow, Appearance.Dim, Appearance.Blur;

        local function Read()
            Appearance:ReadSettings();
        end;

        local function Try(Name, Build)
            local BuildOk, BuildErr = pcall(Build);

            if not BuildOk then
                Console:Log('Appearance controls (' .. Name .. '): ' .. tostring(BuildErr), 'error');
            end;
        end;

        Try('glow', function()
            Group:AddToggle('ShellGlow', { Text = 'Glow'; Default = Glow.Enabled; Tooltip = 'Soft glow around the windows, taskbar and watermark'; Callback = Read; });
            Group:AddToggle('ShellGlowAccent', { Text = 'Glow follows accent color'; Default = Glow.UseAccent; Callback = Read; });
            Group:AddLabel('Glow color'):AddColorPicker('ShellGlowColor', { Default = Glow.Color; Title = 'Glow color'; Callback = Read; });
            Group:AddSlider('ShellGlowStrength', { Text = 'Glow strength'; Default = math.floor(Glow.Strength * 100 + 0.5); Min = 0; Max = 100; Rounding = 0; Suffix = '%'; Callback = Read; });
            Group:AddSlider('ShellGlowSize', { Text = 'Glow size'; Default = Glow.Size; Min = 2; Max = 24; Rounding = 0; Suffix = ' px'; Callback = Read; });
        end);

        Try('dim', function()
            Group:AddToggle('ShellDim', { Text = 'Dim background'; Default = Dim.Enabled; Tooltip = 'Darkens the screen behind the menu while it is open'; Callback = Read; });
            Group:AddSlider('ShellDimAmount', { Text = 'Dim amount'; Default = math.floor(Dim.Amount * 100 + 0.5); Min = 0; Max = 90; Rounding = 0; Suffix = '%'; Callback = Read; });
        end);

        Try('blur', function()
            Group:AddToggle('ShellBlur', { Text = 'Blur background'; Default = Blur.Enabled; Tooltip = 'Blurs the game behind the menu while it is open'; Callback = Read; });
            Group:AddSlider('ShellBlurSize', { Text = 'Blur amount'; Default = Blur.Size; Min = 0; Max = 40; Rounding = 0; Callback = Read; });
        end);

        Appearance:ReadSettings();
    end;

    BuildAppearanceSettings();

    -- the root of a floating window is the ancestor of its body that sits directly under the window's ScreenGui
    local function WindowRoot(Window)
        local Gui, Node = Window.Gui, Window.Body;

        if typeof(Gui) ~= 'Instance' or typeof(Node) ~= 'Instance' then
            return nil;
        end;

        for _ = 1, 16 do
            local Parent = Node.Parent;

            if Parent == nil then
                return nil;
            elseif Parent == Gui then
                return Node;
            end;

            Node = Parent;
        end;

        return nil;
    end;

    for Name, Window in next, Shell.Windows do
        local Root = WindowRoot(Window);

        if not (Root and Appearance:AttachGlow(Root, { Radius = 0; })) then
            Console:Log('Glow: no usable root frame found for the ' .. Name .. ' window.', 'warn');
        end;
    end;

    if typeof(Library.Watermark) == 'Instance' then
        Appearance:AttachGlow(Library.Watermark, { Radius = 0; Boost = 0.8; });
    end;

    if type(Config.GlowTargets) == 'table' then
        for _, Target in next, Config.GlowTargets do
            if not Appearance:AttachGlow(Target, { Radius = 0; }) then
                Console:Log('Glow: GlowTargets entry skipped (not a GuiObject, or it has a layout).', 'warn');
            end;
        end;
    end;

    -- staged entrance: shell chrome first, then main menu if already open
    local FadeToken = 0;

    local function PlayEntrance()
        FadeToken = FadeToken + 1;
        local Token = FadeToken;

        for _, Win in next, Shell.Windows do
            if Win and Win.Gui then
                local Root = Win.Gui;
                if Root:IsA('CanvasGroup') then
                    Root.GroupTransparency = 1;
                    Library:Tween(Root, { GroupTransparency = 0; }, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out));
                elseif Root:IsA('Frame') or Root:IsA('ScreenGui') then
                    -- best-effort on first-level frames
                    for _, Child in next, Root:GetChildren() do
                        if Child:IsA('Frame') and Child.BackgroundTransparency < 1 then
                            local Cache = Child.BackgroundTransparency;
                            Child.BackgroundTransparency = 1;
                            Library:Tween(Child, { BackgroundTransparency = Cache; }, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out));
                        end;
                    end;
                end;
            end;
        end;

        -- taskbar is driven by SetTaskbar; if menu is already open it will animate in
        if (not HideWithMenu) or Library.MenuOpen then
            SetTaskbar(true, false);
        end;

        task.delay(0.32, function()
            if Token ~= FadeToken then return; end;
            -- main window fade is already handled by Library:Toggle when AutoShow / first open
        end);
    end;

    task.defer(PlayEntrance);

    Shell.Taskbar = TaskbarGui;

    function Shell:SetTaskbarVisible(State)
        TaskbarUserVisible = (not not State);
        SetTaskbar(TaskbarUserVisible and ((not HideWithMenu) or Library.MenuOpen), false);
    end;

    function Shell:ToggleWindow(Name)
        local Window = Shell.Windows[Name];

        if Window then
            Window:Toggle();
        end;
    end;

    function Shell:Destroy()
        if Shell.Destroyed then
            return;
        end;

        Shell.Destroyed = true;

        for _, Connection in next, Shell.Connections do
            Connection:Disconnect();
        end;

        for _, Cleanup in next, Shell.Cleanups do
            pcall(Cleanup);
        end;

        local Idx = table.find(Library.MenuListeners, OnMenuToggled);

        if Idx then
            table.remove(Library.MenuListeners, Idx);
        end;

        for _, Window in next, Shell.Windows do
            Window:Destroy();
        end;

        TaskbarGui:Destroy();
    end;

    table.insert(Library.Destroyables, Shell);

    return Shell;
end;

return Module;