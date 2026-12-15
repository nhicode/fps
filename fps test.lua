--[[ AntiLag VFX MAX (Delta) - CHẶN hiệu ứng ngay lúc sinh ra, chỉ ảnh hưởng máy bạn
     Chạy lại script = tự khôi phục bản cũ rồi áp dụng lại.
     Khôi phục thủ công: getgenv().AntiLagVFX.Restore()                      ]]

local CFG = {
    Quality           = 1,     -- 1..21, 1 = thấp nhất
    DisableShadows    = true,  -- bóng đổ (GlobalShadows + CastShadow)
    DisablePostFx     = true,  -- Bloom/Blur/DOF/SunRays/ColorCorrection
    DisableAtmosphere = true,  -- sương mù khí quyển, mây
    DisableParticles  = true,  -- Particle/Trail/Beam/Fire/Smoke/Sparkles/Explosion
    DisableLights     = true, -- đặt true nếu muốn tắt cả đèn (game tối có thể khó nhìn)
    FlattenMaterials  = true,  -- vật liệu -> SmoothPlastic, bỏ phản chiếu
    LowMeshDetail     = true,  -- MeshPart dùng độ chi tiết thấp
    HideDecals        = true, -- ẩn Decal/Texture (mặt nhân vật cũng ẩn)
    HideDecorParts    = true, -- ẩn vật thể không va chạm của map (cây, bảng, trang trí...).
                               -- Chỉ ẩn hình, không đổi va chạm. Vật phẩm nhặt cũng có thể bị ẩn
    SimplifyTerrain   = true,  -- tắt sóng nước, phản chiếu nước, cỏ
    FpsCap            = 0,     -- 0 = giữ nguyên; ví dụ 60
}

local env = (getgenv and getgenv()) or _G
if env.AntiLagVFX then pcall(env.AntiLagVFX.Restore) end

local Lighting = game:GetService("Lighting")
local orig, conns, running = setmetatable({}, { __mode = "k" }), {}, true

local function set(inst, prop, value)
    local ok, cur = pcall(function() return inst[prop] end)
    if not ok or cur == value then return end
    local rec = orig[inst]
    if not rec then rec = {}; orig[inst] = rec end
    if rec[prop] == nil then rec[prop] = cur end
    pcall(function() inst[prop] = value end)
end

local locks = setmetatable({}, { __mode = "k" })
local function lock(inst, prop, value) -- đặt giá trị; game đổi lại thì ép về ngay
    set(inst, prop, value)
    locks[inst] = locks[inst] or {}
    if locks[inst][prop] then return end
    locks[inst][prop] = inst:GetPropertyChangedSignal(prop):Connect(function()
        if not running then return end
        pcall(function() if inst[prop] ~= value then inst[prop] = value end end)
    end)
end

local function apply(o)
    if not running then return end
    if o:IsA("Terrain") then return end

    if CFG.DisableParticles then
        if o:IsA("ParticleEmitter") then
            lock(o, "Enabled", false)
            lock(o, "Lifetime", NumberRange.new(0)) -- :Emit() cũng chết ngay, không hiện hạt
            set(o, "Rate", 0); return
        end
        if o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire") or o:IsA("Smoke")
            or o:IsA("Sparkles") or o:IsA("Highlight") then
            lock(o, "Enabled", false); return
        end
        if o:IsA("Explosion") then set(o, "Visible", false); return end
    end
    if CFG.DisablePostFx and o:IsA("PostEffect") then lock(o, "Enabled", false); return end
    if CFG.DisableAtmosphere then
        if o:IsA("Atmosphere") then
            set(o, "Density", 0); set(o, "Haze", 0); set(o, "Glare", 0); return
        end
        if o:IsA("Clouds") then set(o, "Enabled", false); return end
    end
    if CFG.DisableLights and o:IsA("Light") then set(o, "Enabled", false); return end
    if CFG.HideDecals and o:IsA("Decal") then set(o, "Transparency", 1); return end

    if o:IsA("BasePart") then
        if CFG.DisableShadows then set(o, "CastShadow", false) end
        if CFG.FlattenMaterials then
            set(o, "Material", Enum.Material.SmoothPlastic); set(o, "Reflectance", 0)
        end
        if CFG.HideDecorParts and not o.CanCollide then
            local m = o:FindFirstAncestorOfClass("Model")
            if not (m and m:FindFirstChildOfClass("Humanoid")) and not o:FindFirstAncestorOfClass("Tool") then
                set(o, "LocalTransparencyModifier", 1)
            end
        end
        if CFG.LowMeshDetail and o:IsA("MeshPart") then
            set(o, "RenderFidelity", Enum.RenderFidelity.Performance)
        end
    end
end

local function sweep(root)
    local n = 0
    for _, o in ipairs(root:GetDescendants()) do
        apply(o)
        n = n + 1
        if n % 400 == 0 then task.wait() end -- nhường khung hình, tránh đơ
        if not running then return end
    end
end

-- Cài đặt toàn cục
pcall(function()
    local r = settings().Rendering
    set(r, "QualityLevel", Enum.QualityLevel[string.format("Level%02d", CFG.Quality)])
    if CFG.LowMeshDetail then set(r, "MeshPartDetailLevel", Enum.MeshPartDetailLevel.Level04) end
end)
if CFG.DisableShadows then lock(Lighting, "GlobalShadows", false); lock(Lighting, "ShadowSoftness", 0) end
if CFG.FlattenMaterials then set(Lighting, "EnvironmentSpecularScale", 0) end
if CFG.SimplifyTerrain then
    local t = workspace:FindFirstChildOfClass("Terrain")
    if t then
        set(t, "WaterWaveSize", 0); set(t, "WaterWaveSpeed", 0)
        set(t, "WaterReflectance", 0); set(t, "Decoration", false)
    end
end
if CFG.FpsCap > 0 and setfpscap then pcall(setfpscap, CFG.FpsCap) end

-- Đối tượng mới sinh ra (hiệu ứng skill, map streaming...) cũng bị xử lý
for _, root in ipairs({ workspace, Lighting }) do
    conns[#conns + 1] = root.DescendantAdded:Connect(function(o)
        apply(o) -- chặn ngay lúc sinh ra, trước khung hình đầu tiên
        if o:IsA("BasePart") then task.defer(apply, o) end -- sửa lại nếu game đặt Material sau
    end)
end
for _, root in ipairs({ Lighting, workspace }) do task.spawn(sweep, root) end

local function restore()
    running = false
    for _, t in pairs(locks) do for _, c in pairs(t) do pcall(function() c:Disconnect() end) end end
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for inst, rec in pairs(orig) do
        for p, v in pairs(rec) do pcall(function() inst[p] = v end) end
    end
    env.AntiLagVFX = nil
end
env.AntiLagVFX = { Restore = restore, Config = CFG }
print("[AntiLag] đã bật - khôi phục: getgenv().AntiLagVFX.Restore()")
