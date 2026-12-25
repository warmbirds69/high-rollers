-- Runs every unit suite. Usage (from the repository root): lune run tests/unit/run
local process = require("@lune/process")
local H = require("./Harness")

for _, suite in
	{
		require("./RateLimiter.spec"),
		require("./Validate.spec"),
		require("./Signal.spec"),
		require("./Palette.spec"),
		require("./Seating.spec"),
		require("./TableFill.spec"),
		require("./CircleFit.spec"),
		require("./JoinCode.spec"),
		require("./ServerList.spec"),
		require("./Profile.spec"),
		require("./ProfileService.spec"),
		require("./Economy.spec"),
		require("./Board.spec"),
		require("./BoardService.spec"),
		require("./Pictures.spec"),
		require("./PictureService.spec"),
		require("./Joker.spec"),
		require("./HandsOff.spec"),
		require("./Meltdown.spec"),
		require("./DealersRun.spec"),
		require("./FinalCard.spec"),
		require("./Streak.spec"),
		require("./HostActions.spec"),
		require("./RaisedHands.spec"),
		require("./MapChange.spec"),
		require("./CameraRules.spec"),
		require("./Leaderboards.spec"),
		require("./Cosmetics.spec"),
		require("./Chips.spec"),
		require("./ReplyRules.spec"),
		require("./SightLines.spec"),
		require("./ChipSpots.spec"),
		require("./PuffTimes.spec"),
	}
do
	suite()
end

-- Exits by itself: the pretend servers in ProfileService.spec would keep saving forever.
process.exit(if H.finish() then 0 else 1)
