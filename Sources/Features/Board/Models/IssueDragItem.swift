import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// What a dragged board card carries: the issue number, and its repository
/// so a drop in another repository's board is ignored.
nonisolated public struct IssueDragItem: Sendable, Hashable, Codable,
    Transferable
{
    public let repositoryID: String
    public let number: Int

    public init(repositoryID: String, number: Int) {
        self.repositoryID = repositoryID
        self.number = number
    }

    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
