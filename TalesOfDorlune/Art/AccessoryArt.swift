/// Native 48-pixel paper-doll details. The tiny silhouettes and colours come from the inventory art.
nonisolated struct AccessoryArt: Sendable, Hashable {
    enum Position: Sendable {
        case hand, belt, shoulder
    }

    let position: Position
    let rows: [String]
    let palette: [UInt32]

    private init(_ position: Position, _ rows: [String], _ palette: [UInt32]) {
        self.position = position
        self.rows = rows
        self.palette = palette
    }

    private static func ring(_ band: UInt32, _ stone: UInt32, _ shine: UInt32) -> Self {
        Self(.hand, [" 2 ", "1 3", "010"], [0x31212a, band, stone, shine])
    }

    private static func band(_ metal: UInt32, _ stone: UInt32, _ shine: UInt32) -> Self {
        Self(.hand, [" 11 ", "1321", "0110"], [0x31212a, metal, stone, shine])
    }

    private static func star(_ shade: UInt32, _ middle: UInt32, _ shine: UInt32) -> Self {
        Self(.belt, [" 1   ", "  3  ", "03230", " 222 ", " 0 0 "], [shade, 0x9e6828, middle, shine])
    }

    static let byItem: [String: Self] = [
        "lucky_clover": Self(.shoulder, ["2 3 ", "222 ", "2 21", "  10"],
                            [0x193422, 0x32783c, 0x5cb94d, 0xb2eb77]),
        "ruby_ring": ring(0xdca52d, 0xd82c54, 0xffadb0),
        "novice_ring": ring(0xc87649, 0x5198d9, 0xc1edff),
        "star_charm": star(0x704321, 0xd49420, 0xffe681),
        "power_band": band(0xb22e48, 0x738e9c, 0xe2868d),
        "golden_ball_charm": Self(.belt, [" 1 ", "231", "121", "010"],
                                 [0x613921, 0xa76623, 0xeaa52f, 0xffe58c]),
        "pipers_ring": band(0x9e44b9, 0x83b3c6, 0xe99df4),
        "dragon_tooth_charm": Self(.belt, [" 1 ", "212", " 32", " 32", "20 "],
                                  [0x70503e, 0xdba02c, 0xcdb388, 0xffedbb]),
        "stardust_ring": ring(0xbbd3eb, 0x495ad2, 0xd1e5ff),
        "persimmon_charm": Self(.belt, ["  1  ", " 141 ", "02320", " 222 ", "  0  "],
                                [0x883e1d, 0x9c6a2f, 0xf38a2a, 0xffbb58, 0x70a23c]),
        "emerald_heart_ring": ring(0xedbd49, 0x299b50, 0x94ee9c),
        "gumdrop_star_charm": star(0x823554, 0xd35b86, 0xffbcdb),
        "firepeak_ring": ring(0x766153, 0xe35e30, 0xffb274),
        "stargazer_band": band(0x5656af, 0xeacc52, 0xffe890),
        "honeybee_charm": Self(.belt, ["  1  ", " 232 ", "23232", " 323 ", "  0  "],
                               [0x784219, 0xaa742b, 0xd58a27, 0xffd563]),
        "red_hood_ribbon": Self(.shoulder, ["2   2", "23232", " 020 ", " 2 2 ", "0   0"],
                                [0x731b33, 0xb62843, 0xda3a56, 0xff919f]),
        "swan_feather_brooch": Self(.shoulder, ["   3", "  32", " 320", "310 ", "1   "],
                                    [0x524868, 0x8490b1, 0xbfc5e1, 0xfff8ed]),
        "lotus_dew_charm": Self(.belt, ["  1  ", "  3  ", "24242", " 222 ", "  0  "],
                                [0x7b3157, 0x8e92b4, 0xd65b91, 0xb2ecf1, 0xffadd3]),
        "genies_ring": ring(0xd4a243, 0x356dd2, 0x8eeeff),
        "seven_hearths_ring": Self(.hand, ["243", "1 1", "010"],
                                  [0x44291e, 0xe4ad39, 0xda5966, 0x75b967, 0x9a81d7]),
        "moon_rabbit_charm": Self(.belt, [" 1  ", " 23 ", "2 3 ", "2 33", " 220"],
                                  [0x485471, 0x8e9abb, 0xbecceb, 0xf1eaff]),
        "tidesong_ring": ring(0x519c9b, 0x68ccb2, 0xc1fcea),
        "goldleaf_ring": ring(0xf0ba4c, 0x6ba741, 0xe2eb83),
    ]
}
