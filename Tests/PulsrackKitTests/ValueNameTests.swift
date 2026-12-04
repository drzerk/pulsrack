import Testing
@testable import PulsrackKit

@Test func valuesShowTheDeviceNames() throws {
    func shown(_ kind: RytmPageKind, _ short: String, _ value: Int, machine: RytmMachine = .bdHard) throws -> String {
        var parameter = try #require(RytmPage(kind: kind, trackNumber: 1, machine: machine)[short: short])
        parameter.setClamped(value)
        return parameter.displayValue(machine: machine)
    }
    #expect(try shown(.filter, "TYP", 6) == "PK")
    #expect(try shown(.lfo, "DST", 20) == "FLT FRQ")
    #expect(try shown(.lfo, "DST", 41) == "NONE")
    #expect(try shown(.lfo, "WAV", 2) == "SQR")
    #expect(try shown(.lfo, "MOD", 1) == "TRIG")
    #expect(try shown(.lfo, "MUL", 12) == "·1")
    #expect(try shown(.fxLFO, "DST", 3) == "DEL FDB")
    #expect(try shown(.compressor, "RAT", 3) == "MAX")
    #expect(try shown(.filter, "FRQ", 57) == "57")
}

@Test func everyListMatchesTheParameterRange() {
    for kind in RytmPageKind.allCases {
        for var parameter in RytmPage(kind: kind, trackNumber: 1).parameters {
            parameter.setClamped(parameter.maxValue)
            #expect(!parameter.displayValue(machine: .bdHard).isEmpty, "\(parameter.name)")
        }
    }
}
