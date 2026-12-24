//
//  LyricSlot.swift
//  Dynamac — how much room the lyric line gets on the Now Playing card.
//

/// The card picks the largest slot that fits, so nothing is ever cut off.
enum LyricSlot {
    case full
    case compact
    case none
}
