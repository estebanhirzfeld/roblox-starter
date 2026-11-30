--!strict
-- JuiceKitStart.client.luau
-- Starts client-side tag animation and optional ambience on join.
-- Named JuiceKitStart so it never collides with the JuiceKit ModuleScript (same parent, same name
-- would make script.Parent.JuiceKit resolve to this LocalScript).

local JuiceKit = require(script.Parent:WaitForChild("JuiceKit"))

JuiceKit.start()
