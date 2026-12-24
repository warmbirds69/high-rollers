--!strict
-- Uploaded asset ids. Replace 0 with the id Roblox gives you after uploading.

local Assets = {}

-- assets/icons/atlas.png (512x256, 64px cells, white Lucide icons tinted in code).
-- Upload once: Studio > View > Asset Manager > Bulk Import, or Creator Hub > Decals.
Assets.IconAtlas = 118245399660284

-- assets/icons/hud-icons.png (1024x1024, tools/icon-atlas/build-hud.cjs): full-colour HUD
-- icons, card pips and court portraits. Upload as an Image (not a Decal). While this is 0
-- the HUD falls back to the white icons above and the cards to plain suit symbols.
Assets.HudIcons = 115181086693133

return table.freeze(Assets)
