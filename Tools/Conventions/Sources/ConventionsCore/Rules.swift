/// Every rule the checker checks, by group, in the order of CONVENTIONS.md.
/// A new rule is added here.
enum Rules {
    static let all: [any Rule] = [
        // Layout
        Tabs(),
        TrailingWhitespace(),
        LoneBrace(),
        Indentation(),
        Alignment(),
        BlankLines(),
        BrokenList(),
        OperatorFirst(),
        OperatorSpacing(),
        TightRange(),
        RangeOperand(),
        CaseBody(),
        CaseComment(),
        // Declarations
        TopLevelCodeFirst(),
        MemberOrder(),
        StoredLet(),
        WrittenInitializer(),
        ClosureDefault(),
        MultiLineTernary(),
        PublicSendable(),
        StructuredConcurrency(),
        // Optionals
        ForceUnwrap(),
        // Guards and cases
        GuardElse(),
        NestedGuard(),
        GuardInLoop(),
        CaseCondition(),
        NestedSwitch(),
        // Qualification
        SelfQualification(),
    ]
}
