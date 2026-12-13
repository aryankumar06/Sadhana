import FamilyControls

// `FamilyActivitySelection` is an immutable-by-copy value type made of opaque, Codable tokens, but Apple's SDK
// does not declare it `Sendable`. Focus passes it between its own actors (selection store, shield service) and
// the main actor (picker binding), so the conformance is asserted once here.
extension FamilyActivitySelection: @retroactive @unchecked Sendable {}
