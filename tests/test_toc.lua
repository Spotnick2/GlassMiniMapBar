-- The manifest, a silent login on any client build, and the media the material names.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The kit's: interface 16001, the version token, every listed file exists and
-- is listed once.
Kit.checkToc(TOC)
local toc = io.open(TOC):read("*a")
check(toc:find("## SavedVariables: GlassMiniMapBarDB", 1, true), "saved variables declared")
check(toc:find("## X-Curse-Project-ID: 1715522", 1, true), "CurseForge project ID (1715522)")
check(toc:find("## X-Wago-ID: vNAW5gKo\n", 1, true), "Wago project ID (vNAW5gKo): the wago job uploads to it")
-- The library first: Glass.lua's BuildGlass calls LibStub("LibGlass-1.0") at ADDON_LOADED.
eq(tocLines()[1], LIBGLASS_XML, "LibGlass-1.0 loads first")
eq(tocFiles(true)[1], "Libs/LibStub/LibStub.lua", "then the vendored LibStub")
eq(tocFiles()[1], "Compat.lua", "Compat is the first addon file")
eq(tocFiles()[#tocFiles()], "GlassMiniMapBar.lua", "bootstrap loads last")
-- The packager replaces its tokens in EVERY file, not just the TOC: a token
-- written whole in Lua ships as the version (v1.0.1's IsDevelopmentCopy
-- compared against "v1.0.1"). Assemble it at runtime instead.
for _, f in ipairs(tocFiles(true)) do
    local src = io.open(f, "rb"):read("*a")
    local token = src:match("@project%-[%w-]+@") or src:match("@file%-[%w-]+@")
    check(not token, f .. " holds no packager token (found " .. tostring(token) .. ")")
end

-- No login says anything about the client's build, or anything at all, on a
-- build nothing here names (#59): a deployed copy, an unpackaged checkout and a
-- release, at a login and at a /reload, through the late rescans and a zone
-- change. The build an older version saved goes, and none is saved again.
for _, version in ipairs({ "dev", "@project-version@", "v1.0.0" }) do
    for _, reload in ipairs({ false, true }) do
        local what = version .. (reload and " at a /reload" or " at a login")
        WoW.build, WoW.version = "99999", version
        local saved = { seenBuild = "1.60.1.70205" }
        loadAddon({ db = saved, reload = reload })
        WoW.step(11)   -- past the last rescan (10 s)
        WoW.fire("PLAYER_ENTERING_WORLD", false, false)
        WoW.flushTimers(0)
        eq(table.concat(WoW.chat, "\n"), "", what .. ": the chat stays empty")
        eq(GlassMiniMapBarDB, saved, what .. ": the saved table is the one loaded")
        eq(saved.seenBuild, nil, what .. ": the saved build is gone")
        for k, v in pairs(saved) do
            check(not tostring(v):find("99999", 1, true), what .. ": no build saved in " .. tostring(k))
        end
    end
end
WoW.build, WoW.version = "71037", "v1.0.0"
loadAddon()

-- Every texture the material names ships with the library (Libs\LibGlass-1.0\Media
-- in the package; the checkout's Media/ here). Ours (the orb) are in Media/.
local root = libGlassRoot()
for size, S in pairs(GlassMiniMapBar.Glass.SIZES) do
    for _, key in ipairs({ "mask", "rim", "dark", "shadow" }) do
        local f = root .. "/Media/" .. S[key] .. ".tga"
        check(io.open(f, "rb") ~= nil, size .. " texture exists: " .. f)
    end
end
for _, t in ipairs({ "grain", "track_fade" }) do
    check(io.open(root .. "/Media/" .. t .. ".tga", "rb") ~= nil, "library texture exists: " .. t)
end
for _, t in ipairs({ "orb_mask", "orb_rim", "orb_dark", "orb_shadow" }) do
    check(io.open("Media/" .. t .. ".tga", "rb") ~= nil, "orb texture exists: " .. t)
end
-- Media/ holds our own art only: a library texture left here would be dead weight.
for _, t in ipairs({ "grain", "rim5", "body_mask", "bar_fill" }) do
    check(io.open("Media/" .. t .. ".tga", "rb") == nil, "no copy of the library's " .. t .. " in Media/")
end

-- Glass.MEDIA points into the embedded copy, where the packager puts it; the
-- orb's textures stay in our own folder.
eq(GlassMiniMapBar.Glass.MEDIA, "Interface\\AddOns\\GlassMiniMapBar\\Libs\\LibGlass-1.0\\Media\\", "Glass.MEDIA is the embedded copy's")
eq(GlassMiniMapBar.Orb.MEDIA, "Interface\\AddOns\\GlassMiniMapBar\\Media\\", "Orb.MEDIA is our own folder")
check(GlassMiniMapBar.Glass ~= LibStub("LibGlass-1.0"), "Glass is our own instance, not the library")
local orb = 0
for _, r in ipairs({ launcher():GetRegions() }) do
    local f = r._file
    if type(f) == "string" and f:find("orb_", 1, true) then
        orb = orb + 1
        eq(f:sub(1, #GlassMiniMapBar.Orb.MEDIA), GlassMiniMapBar.Orb.MEDIA, "orb texture drawn from our Media: " .. f)
    end
end
check(orb > 0, "the launcher wears the orb")

done("test_toc")
