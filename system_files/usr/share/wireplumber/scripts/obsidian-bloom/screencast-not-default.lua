-- Obsidian Bloom: a screen capture is never the "default camera".
-- At login Instant Replay starts before the webcam has been found, so the screen-share node was the only
-- Video/Source and became the default one. WirePlumber then marked the recorder "follow the default"
-- (linking-utils checkFollowDefault: target.node = -1) and, when the webcam appeared a second later, moved the
-- recorder onto the webcam: replay lost its picture on every login. The same happened to any screen share when a
-- webcam was plugged in. Keeping portal nodes out of the default-video-source choice stops it at the root, and
-- apps asking for "the camera" can't be handed the screen either.
log = Log.open_topic ("s-default-nodes")

SimpleEventHook {
  name = "obsidian-bloom/screencast-not-default",
  before = { "default-nodes/find-selected-default-node", "default-nodes/find-stored-default-node",
             "default-nodes/find-best-default-node" },
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "select-default-node" },
      Constraint { "default-node.type", "=", "video.source" },
    },
  },
  execute = function (event)
    local nodes = event:get_data ("available-nodes")
    nodes = nodes and nodes:parse ()
    if not nodes then
      return
    end
    local kept = {}
    for _, props in ipairs (nodes) do
      if tostring (props ["node.name"]):find ("xdg-desktop-portal", 1, true) == 1 then
        log:info ("not a camera, ignoring " .. tostring (props ["node.name"]))
      else
        table.insert (kept, Json.Object (props))
      end
    end
    event:set_data ("available-nodes", Json.Array (kept))
  end
}:register ()
