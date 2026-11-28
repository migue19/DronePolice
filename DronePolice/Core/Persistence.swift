//
//  Persistence.swift
//  DronePolice
//
//  Core Data sin depender del AppDelegate: con el ciclo de vida de SwiftUI,
//  `UIApplication.shared.delegate` ya no es nuestra clase y el cast truena.
//

import CoreData

final class Persistence {
    static let shared = Persistence()

    let container: NSPersistentContainer

    var viewContext: NSManagedObjectContext { container.viewContext }

    private init() {
        container = NSPersistentContainer(name: "DronePolice")
        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                fatalError("No se pudo abrir la base local: \(error), \(error.userInfo)")
            }
        }
    }

    func save() {
        let context = container.viewContext
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            print("No se pudo guardar en la base local: ", error)
        }
    }
}
