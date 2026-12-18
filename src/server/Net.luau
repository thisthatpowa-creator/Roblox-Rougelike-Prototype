-- Creates the two remotes everything else talks through.
-- Action:   client -> server ("Hit", "Dodge", "Guard", "Cast")
-- Feedback: server -> client ("Hurt", "Parry", "Wave", "EnemyDied", ...)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local Action = Instance.new("RemoteEvent")
Action.Name = "Action"
Action.Parent = folder

local Feedback = Instance.new("RemoteEvent")
Feedback.Name = "Feedback"
Feedback.Parent = folder

folder.Parent = ReplicatedStorage

return {
	Action = Action,
	Feedback = Feedback,
}
