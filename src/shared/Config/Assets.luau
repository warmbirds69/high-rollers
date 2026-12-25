--!strict
-- Uploaded asset ids. Replace 0 with the id Roblox gives you after uploading.

local Assets = {}

-- assets/icons/atlas.png (512x256, 64px cells, white Lucide icons tinted in code).
-- Upload once: Studio > View > Asset Manager > Bulk Import, or Creator Hub > Decals.
Assets.IconAtlas = 118245399660284

-- assets/icons/hud-icons.png (1024x1024, tools/icon-atlas/build-hud.cjs): full-colour HUD
-- icons, card pips and court portraits. Upload as an Image (not a Decal). While this is 0
-- the HUD falls back to the white icons above and the cards to plain suit symbols.
Assets.HudIcons = 103158222133298

-- assets/icons/game-*.png: the pictures in the game picker (tools/game-pictures).
Assets.GameDealersRun = 118270030809223
Assets.GameMeltdown = 76993808247466
Assets.GameHandsOff = 121741751794370
Assets.GameJoker = 108281312752394

-- assets/rooms/*.jpg: the picture of each room on Create a room (Config/Environments).
Assets.RoomGoldRoom = 77579440862830
Assets.RoomYacht = 84453495549108
Assets.RoomSkyJet = 110205334713113
Assets.RoomRooftop = 121831735974397

-- assets/cards/*.png: a room's own card back, suits, emblem and portraits (tools/card-art,
-- read by UI/Components/PlayingCard).
Assets.CardsYacht = 123090106302263
Assets.CardsSkyJet = 106527875738547
Assets.CardsRooftop = 123707758321376
-- The same for the VIP deck (Config/CardDecks).
Assets.CardsVip = 90727315116217

-- assets/icons/emote-*.png: the Emote Wheel (tools/icon-atlas/build-wheel.cjs).
Assets.EmoteWheel = 137449000779473
Assets.EmoteArt = 137709475471446

return table.freeze(Assets)
