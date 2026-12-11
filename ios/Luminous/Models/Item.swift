//
//  Item.swift
//  Luminous
//
//  Created by raymond on 2026/12/8.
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
