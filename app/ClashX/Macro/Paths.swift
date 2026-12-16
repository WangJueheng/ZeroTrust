//
//  Paths.swift
//  ClashX
//
//  Created by CYC on 2018/8/26.
//  Copyright © 2018年 west2online. All rights reserved.
//
import Foundation

let kConfigFolderPath = "\(NSHomeDirectory())/.config/zerotrust/"

let kDefaultConfigFilePath = "\(kConfigFolderPath)config.yaml"

enum Paths {
    static func localConfigPath(for name:String)->String {
        let base=kConfigFolderPath+name
        for ext in [".yaml",".yml",".YAML",".YML"] where FileManager.default.fileExists(atPath:base+ext){return base+ext}
        return base+".yaml"
    }

    static func configFileName(for name: String) -> String {
        return "\(name).yaml"
    }
}
