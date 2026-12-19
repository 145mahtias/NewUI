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

    local function WindowPosition(Name, X, Y)
        local Positions = Config.Positions;
        return (Positions and Positions[Name]) or UDim2.fromOffset(X, Y);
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
            Position = WindowPosition('Console', 175, 665);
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
            Position = WindowPosition('ESPPreview', 745, 60);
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
        local DragSensitivity = 0.012;        -- radians per pixel of horizontal mouse movement, untuned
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
            'BaseScript', 'Tool', 'Sound', 'BillboardGui', 'SurfaceGui', 'ForceField', 'Highlight',
            'ParticleEmitter', 'Trail', 'Beam', 'Fire', 'Smoke', 'Sparkles', 'Light',
        };

        local Avatar = nil;
        local AvatarHeight, AvatarCenterY = 0, 0;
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

            if Avatar then
                Avatar:Destroy();
                Avatar = nil;
            end;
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

            if Console then
                Console:Log('ESP preview avatar loaded (' .. Source .. ', ' .. #SkeletonPairs .. ' skeleton segments).', 'success');
            end;

            return true;
        end;

        -- Click and hold turns the avatar with the mouse and stops the automatic spin until the button is released.
        Hit.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Dragging = true;

                if Window.Gui.DisplayOrder ~= Library.TopOrder then
                    Window.Gui.DisplayOrder = Library:NextOrder();
                end;
            end;
        end);

        Track(InputService.InputEnded:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Dragging = false;
            end;
        end));

        Track(InputService.InputChanged:Connect(function(Input)
            if Dragging and Input.UserInputType == Enum.UserInputType.MouseMovement then
                Angle = Angle + Input.Delta.X * DragSensitivity;
            end;
        end));

        Track(LocalPlayer.CharacterAdded:Connect(function()
            NeedsReload = true;
            NextTry = os.clock() + 2;
        end));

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
                Avatar:PivotTo(CFrame.Angles(0, Angle, 0));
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
            Position = WindowPosition('Config', 1060, 60);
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
            Position = WindowPosition('PlayerList', 745, 435);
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
                    Select(PlayerList.Selected == Player and nil or Player);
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

    -- < Taskbar >

    local TaskbarGui = Instance.new('ScreenGui');
    ProtectGui(TaskbarGui);

    TaskbarGui.Name = 'LinoriaTaskbar';
    TaskbarGui.ZIndexBehavior = Enum.ZIndexBehavior.Global;
    TaskbarGui.ResetOnSpawn = false;
    TaskbarGui.DisplayOrder = 10000;
    TaskbarGui.Parent = CoreGui;

    local ButtonSize, Gap, Pad = 32, 4, 6;
    local Entries = {
        { Name = 'UI'; Tip = 'Menu'; };
        { Name = 'ESP'; Tip = 'ESP preview'; Window = Shell.Windows.ESPPreview; };
        { Name = 'Config'; Tip = 'Config'; Window = Shell.Windows.Config; };
        { Name = 'Console'; Tip = 'Console'; Window = Shell.Windows.Console; };
        { Name = 'Players'; Tip = 'Player list'; Window = Shell.Windows.PlayerList; };
    };

    local BarWidth = Pad * 2 + #Entries * ButtonSize + (#Entries - 1) * Gap;
    local BarHeight = Pad * 2 + ButtonSize;

    local BarOuter = Library:Create('Frame', {
        AnchorPoint = Vector2.new(0.5, 0);
        BackgroundColor3 = Color3.new(0, 0, 0);
        BorderSizePixel = 0;
        Position = UDim2.new(0.5, 0, 0, 8);
        Size = UDim2.fromOffset(BarWidth + 2, BarHeight + 2);
        ZIndex = 1;
        Parent = TaskbarGui;
    });


    local BarInner = Library:Create('Frame', {
        BackgroundColor3 = Library.MainColor;
        BorderColor3 = Library.AccentColor;
        BorderMode = Enum.BorderMode.Inset;
        Position = UDim2.new(0, 1, 0, 1);
        Size = UDim2.new(1, -2, 1, -2);
        ZIndex = 2;
        Parent = BarOuter;
    });

    Library:AddToRegistry(BarInner, {
        BackgroundColor3 = 'MainColor';
        BorderColor3 = 'AccentColor';
    });

    local function Rect(Parent, X, Y, W, H, Radius)
        local Frame = Library:Create('Frame', {
            BackgroundColor3 = Library.FontColor;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(X, Y);
            Size = UDim2.fromOffset(W, H);
            ZIndex = 5;
            Parent = Parent;
        });

        return Frame;
    end;

    -- Icons are drawn from frames so they need no asset ids. Config.IconImages = { UI = 'rbxassetid://...' } swaps any of them for an image.
    local IconBuilders = {
        UI = function(Canvas, Add)
            for _, At in next, { { 1, 1 }, { 9, 1 }, { 1, 9 }, { 9, 9 } } do
                Add(Rect(Canvas, At[1], At[2], 6, 6, 1), 'BackgroundColor3');
            end;
        end;

        ESP = function(Canvas, Add)
            local L, T, R, B, Len, Th = 1, 1, 15, 15, 5, 2;

            Add(Rect(Canvas, L, T, Len, Th), 'BackgroundColor3');
            Add(Rect(Canvas, L, T, Th, Len), 'BackgroundColor3');
            Add(Rect(Canvas, R - Len, T, Len, Th), 'BackgroundColor3');
            Add(Rect(Canvas, R - Th, T, Th, Len), 'BackgroundColor3');
            Add(Rect(Canvas, L, B - Th, Len, Th), 'BackgroundColor3');
            Add(Rect(Canvas, L, B - Len, Th, Len), 'BackgroundColor3');
            Add(Rect(Canvas, R - Len, B - Th, Len, Th), 'BackgroundColor3');
            Add(Rect(Canvas, R - Th, B - Len, Th, Len), 'BackgroundColor3');
            Add(Rect(Canvas, 6, 6, 4, 4, 2), 'BackgroundColor3');
        end;

        Config = function(Canvas, Add)
            for _, At in next, { { 2, 4 }, { 7, 9 }, { 12, 3 } } do
                Add(Rect(Canvas, 1, At[1], 14, 2), 'BackgroundColor3');
                Add(Rect(Canvas, At[2], At[1] - 2, 3, 6, 1), 'BackgroundColor3');
            end;
        end;

        Console = function(Canvas, Add)
            local Label = Library:Create('TextLabel', {
                BackgroundTransparency = 1;
                Font = Enum.Font.Code;
                Size = UDim2.fromScale(1, 1);
                Text = '>_';
                TextColor3 = Library.FontColor;
                TextSize = 14;
                ZIndex = 5;
                Parent = Canvas;
            });

            Add(Label, 'TextColor3');
        end;

        Players = function(Canvas, Add)
            Add(Rect(Canvas, 5, 0, 6, 6, 3), 'BackgroundColor3');
            Add(Rect(Canvas, 2, 8, 12, 8, 4), 'BackgroundColor3');
        end;
    };

    local function MakeTaskbarButton(Index, Entry, Callback)
        local Button = { Name = Entry.Name; Active = false; Parts = {}; };

        local Frame = Library:Create('Frame', {
            BackgroundColor3 = Library.BackgroundColor;
            BackgroundTransparency = 1;
            BorderSizePixel = 0;
            Position = UDim2.fromOffset(Pad + (Index - 1) * (ButtonSize + Gap), Pad);
            Size = UDim2.fromOffset(ButtonSize, ButtonSize);
            ZIndex = 3;
            Parent = BarInner;
        });

        Library:AddToRegistry(Frame, { BackgroundColor3 = 'BackgroundColor'; });

        local Underline = Rect(Frame, 9, 28, 14, 2, 1);
        Underline.BackgroundColor3 = Library.AccentColor;
        Underline.Visible = false;
        Library:AddToRegistry(Underline, { BackgroundColor3 = 'AccentColor'; });

        local Canvas = Library:Create('Frame', {
            AnchorPoint = Vector2.new(0.5, 0.5);
            BackgroundTransparency = 1;
            Position = UDim2.new(0.5, 0, 0.5, -1);
            Size = UDim2.fromOffset(16, 16);
            ZIndex = 4;
            Parent = Frame;
        });

        local function StateColor()
            return Button.Active and Library.AccentColor or Library.FontColor;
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
                Size = UDim2.fromOffset(18, 18);
                ZIndex = 5;
                Parent = Canvas;
            }), 'ImageColor3');
        else
            IconBuilders[Entry.Name](Canvas, Add);
        end;

        function Button:SetActive(State)
            Button.Active = (not not State);
            Underline.Visible = Button.Active;

            for _, Item in next, Button.Parts do
                Item[1][Item[2]] = StateColor();
            end;
        end;

        local HoverInfo = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out);

        Frame.MouseEnter:Connect(function()
            TweenService:Create(Frame, HoverInfo, { BackgroundTransparency = 0; }):Play();
        end);

        Frame.MouseLeave:Connect(function()
            TweenService:Create(Frame, HoverInfo, { BackgroundTransparency = 1; }):Play();
        end);

        Frame.InputBegan:Connect(function(Input)
            if Input.UserInputType == Enum.UserInputType.MouseButton1 then
                Library:SafeCallback(Callback);
            end;
        end);

        Library:AddToolTip(Entry.Tip, Frame);

        Button.Frame = Frame;
        Shell.Buttons[Entry.Name] = Button;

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
            if Window then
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
    end;

    local function OnMenuToggled(State)
        Shell.Buttons.UI:SetActive(State);
    end;

    table.insert(Library.MenuListeners, OnMenuToggled);
    Shell.Buttons.UI:SetActive(Library.MenuOpen);

    -- Optional hotkeys: Config.Hotkeys = { ESP = Enum.KeyCode.F1, Console = Enum.KeyCode.F2, ... }
    if type(Config.Hotkeys) == 'table' then
        Track(InputService.InputBegan:Connect(function(Input, Processed)
            if Processed or Input.UserInputType ~= Enum.UserInputType.Keyboard then
                return;
            end;

            for Name, KeyCode in next, Config.Hotkeys do
                local Button = Shell.Buttons[Name];

                if Button and Input.KeyCode == KeyCode then
                    Library:SafeCallback(function()
                        for _, Entry in next, Entries do
                            if Entry.Name == Name then
                                if Entry.Window then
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

    Shell.Taskbar = TaskbarGui;

    function Shell:SetTaskbarVisible(State)
        TaskbarGui.Enabled = (not not State);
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
