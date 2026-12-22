/// A picker choice belongs to this app launch, independently of any frame stream.
public enum CaptureSource<Filter> {
    case required, direct, display(Filter), window(Filter)

    public var filter: Filter? {
        switch self {
        case .display(let value), .window(let value): return value
        default: return nil
        }
    }

    public var needsAccess: Bool {
        if case .required = self { return true }
        return false
    }

    public func afterMatch(directAccess: @autoclosure () -> Bool) -> Self {
        switch self {
        case .display, .required: return self
        case .direct, .window: return directAccess() ? .direct : .required
        }
    }

    public func canScan(_ mode: Mode, foreground: Bool, automatic: Bool, pending: Bool) -> Bool {
        !needsAccess && mode == .live && foreground && (automatic || pending)
    }
}
