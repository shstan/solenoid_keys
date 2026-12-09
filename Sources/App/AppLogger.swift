// AppLogger.swift
// Centralized unified logging categories for Solenoid Keys.
//
// View live diagnostics from Terminal with:
//   log stream --level info --predicate 'subsystem == "local.SolenoidKeys"'

import os

enum AppLogger {
    private static let subsystem = "local.SolenoidKeys"

    static let main     = Logger(subsystem: subsystem, category: "main")
    static let haptics  = Logger(subsystem: subsystem, category: "haptics")
    static let keyboard = Logger(subsystem: subsystem, category: "keyboard")
    static let engine   = Logger(subsystem: subsystem, category: "engine")
}
