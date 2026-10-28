//
//  Item.swift
//  Waypoint
//
//  Created by SungHwan Park on 2026-10-28.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
