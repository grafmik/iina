//
//  SavedSession.swift
//  iina
//
//  Created by grafmik on 2/12/2026.
//  Copyright © 2026 lhc. All rights reserved.
//

import Cocoa

/// The players open when IINA quits, opened again when IINA is launched.
///
/// The playback position is not saved here: mpv's watch later feature saves it when a player is closed and resumes playback from it
/// when the file is opened again. As IINA turns this feature on with the "Resume last playback position" setting, players are only
/// saved and opened again when this setting is on. A saved session is only opened when IINA is launched without files to open.
enum SavedSession {

  /// What is saved of a player.
  struct Player {
    let url: URL
    let paused: Bool
    let fullScreen: Bool
    let musicMode: Bool
    /// Frame of the window outside full screen.
    let windowFrame: NSRect?

    private enum Field {
      static let url = "url"
      static let paused = "paused"
      static let fullScreen = "fullScreen"
      static let musicMode = "musicMode"
      static let windowFrame = "windowFrame"
    }

    /// Reads the state of a player showing a file, `nil` for a player without file.
    init?(_ player: PlayerCore) {
      guard player.info.state.active, let url = player.info.currentURL, url.isFileURL || url.scheme != nil,
            let window = player.currentWindow,
            window.isVisible || window.isMiniaturized || player.mainWindow.pipStatus == .inPIP else { return nil }
      // A file marked for deletion is moved to the trash when its window is closed.
      guard url != player.fileMarkedForDeletion else { return nil }
      self.url = url
      paused = player.info.state == .paused
      musicMode = player.isInMiniPlayer
      fullScreen = !musicMode && player.mainWindow.fsState.isFullscreen
      windowFrame = player.mainWindow.pipStatus == .inPIP ? nil
        : player.mainWindow.fsState.priorWindowedFrame ?? player.mainWindow.window?.frame
    }

    init?(dictionary: [String: Any]) {
      guard let string = dictionary[Field.url] as? String, let url = URL(string: string) else { return nil }
      self.url = url
      paused = dictionary[Field.paused] as? Bool ?? false
      fullScreen = dictionary[Field.fullScreen] as? Bool ?? false
      musicMode = dictionary[Field.musicMode] as? Bool ?? false
      windowFrame = (dictionary[Field.windowFrame] as? String).map(NSRectFromString)
    }

    var dictionary: [String: Any] {
      var dictionary: [String: Any] = [Field.url: url.absoluteString, Field.paused: paused,
                                       Field.fullScreen: fullScreen, Field.musicMode: musicMode]
      if let windowFrame {
        dictionary[Field.windowFrame] = NSStringFromRect(windowFrame)
      }
      return dictionary
    }

    /// The screen showing the center of the window, `nil` if this screen is no longer connected.
    var screen: NSScreen? {
      guard let windowFrame else { return nil }
      let center = NSPoint(x: windowFrame.midX, y: windowFrame.midY)
      return NSScreen.screens.first { $0.frame.contains(center) }
    }

    /// Whether the given player is showing the file saved.
    func isShown(by player: PlayerCore) -> Bool {
      guard let currentURL = player.info.currentURL else { return false }
      if url.isFileURL || currentURL.isFileURL {
        return url.isFileURL && currentURL.isFileURL && url.path == currentURL.path
      }
      return url.absoluteString.removingPercentEncoding == currentURL.absoluteString.removingPercentEncoding
    }
  }

  /// Saves the players showing a file. Must be called before closing the windows when IINA quits.
  static func save() {
    guard Preference.bool(for: .resumeLastPosition) else {
      Preference.set(nil, for: .iinaSavedSession)
      return
    }
    // From back to front, so that the front window is opened last and ends up in front.
    let windows = Array(NSApp.orderedWindows.reversed())
    let players = PlayerCore.playerCores.compactMap { player -> (order: Int, state: Player)? in
      guard let state = Player(player) else { return nil }
      return (player.currentWindow.flatMap { windows.firstIndex(of: $0) } ?? -1, state)
    }.sorted { $0.order < $1.order }.map(\.state)
    Logger.log("Saving \(players.count) open player(s) to open them again at the next launch")
    Preference.set(players.isEmpty ? nil : players.map(\.dictionary), for: .iinaSavedSession)
  }

  /// Opens the players saved when IINA last quit.
  /// - Returns: `true` if players were opened, `false` if there were none to open.
  static func restore() -> Bool {
    guard let saved = Preference.array(for: .iinaSavedSession) else { return false }
    // Forgotten before opening anything, so that a file making IINA crash is not opened again at every launch.
    Preference.set(nil, for: .iinaSavedSession)
    guard Preference.bool(for: .resumeLastPosition) else { return false }
    let players = saved.compactMap { ($0 as? [String: Any]).flatMap(Player.init(dictionary:)) }.filter {
      // A file deleted or moved since cannot be opened. Files of cloud storage not downloaded exist and are downloaded when opened.
      !$0.url.isFileURL || FileManager.default.fileExists(atPath: $0.url.path)
    }
    for state in players {
      Logger.log("Opening again \(state.url.lastPathComponent), open when IINA quit")
      let player = PlayerCore.newPlayerCore
      player.savedSessionState = state
      player.openURL(state.url)
      if state.musicMode {
        player.switchToMiniPlayer()
      }
    }
    return !players.isEmpty
  }

  /// Players opened again waiting for their turn to enter full screen.
  private static var playersWaitingForFullScreen: [PlayerCore] = []
  /// Checks whether the window put in full screen last has finished entering it.
  private static var fullScreenTimer: Timer?

  /// Puts the window of a player opened again in full screen, once the windows put in full screen before it are.
  ///
  /// AppKit fails to put a window in full screen while another window is entering full screen, so when several windows were in full
  /// screen they enter it one after the other.
  static func enterFullScreen(_ player: PlayerCore) {
    playersWaitingForFullScreen.append(player)
    if fullScreenTimer == nil {
      enterNextFullScreen()
    }
  }

  private static func enterNextFullScreen() {
    guard !playersWaitingForFullScreen.isEmpty else { return }
    let player = playersWaitingForFullScreen.removeFirst()
    guard let window = player.mainWindow, player.info.state.active, !player.isInMiniPlayer,
          window.fsState == .windowed else {
      enterNextFullScreen()
      return
    }
    window.toggleWindowFullScreen()
    // AppKit only reports that the window is entering full screen once the animation starts.
    let start = Date()
    var started = false
    fullScreenTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
      let finished: Bool
      switch window.fsState {
      case .animating:
        started = true
        finished = false
      case .fullscreen:
        finished = true
      case .windowed:
        // Back to a window after the animation started: AppKit failed to enter full screen.
        finished = started
      }
      guard finished || Date().timeIntervalSince(start) > 5 else { return }
      timer.invalidate()
      fullScreenTimer = nil
      enterNextFullScreen()
    }
  }
}

extension PlayerCore {
  /// The state saved when IINA quit, while this player opens the file it was saved for.
  var restoredState: SavedSession.Player? {
    guard let state = savedSessionState, state.isShown(by: self) else { return nil }
    return state
  }
}
