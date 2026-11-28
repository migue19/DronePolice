//
//  String.swift
//  DronePolice
//
//  Created by Miguel Mexicano Herrera on 05/12/21.
//  Copyright © 2021 Miguel Mexicano Herrera. All rights reserved.
//

import Foundation
import CryptoKit
extension String {
    /// Función que encapsula la llamada al archivo strings del proyecto.
    ///     - Returns: Regresa el texto correcto del archivo strings o el mismo.
    var localized: String {
        return NSLocalizedString(self, tableName: nil, bundle: Bundle.main, value: "", comment: "")
    }
}

extension String {
    /// MD5 en hexadecimal (el backend recibe así la contraseña al iniciar sesión).
    /// Reemplaza a `md5()` de CryptoSwift, que se dejó de usar.
    func md5() -> String {
        Insecure.MD5.hash(data: Data(utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

