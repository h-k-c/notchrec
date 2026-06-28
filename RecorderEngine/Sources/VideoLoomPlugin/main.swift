// VideoLoom AuraLink plugin.
// Spawned by AuraLink, communicates via JSON-RPC on stdin/stdout.
// Watches ~/Library/Application Support/com.videoloom/island-state.json
// for state changes written by the main VideoLoom app.
// Writes action commands to island-command.json for VideoLoom to execute.

import Foundation

PluginSession().run()
