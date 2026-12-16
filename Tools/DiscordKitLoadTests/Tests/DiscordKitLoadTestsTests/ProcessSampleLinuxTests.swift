// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ProcessSampleLinuxTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import Testing

/// Bounded procfs parsing controls for a live Linux RSS gauge.
@Suite("Linux process RSS parsing")
struct ProcessSampleLinuxTests {
    /// Converts only the resident page field with the selected positive page size.
    @Test func validStatmUsesResidentPages() {
        #expect(ProcessSample.parseLinuxStatm("10 3 2 1 0 1 0\n", pageSize: 4_096) == 12_288)
        #expect(ProcessSample.parseLinuxStatm("10\t0 2 1 0 1 0\n", pageSize: 4_096) == 0)
    }

    /// Truncation, malformed fields and contradictory page counts stay unavailable.
    @Test func malformedStatmDoesNotFabricateRSS() {
        let invalid = ["", "10 3 2 1 0 1 0", "10 3\n", "10 3 2 1 0 1 0 7\n",
            "10 -3 2 1 0 1 0\n", "10 3x 2 1 0 1 0\n", "10 11 2 1 0 1 0\n",
            "10 3\n2 1 0 1 0\n",
            String(repeating: "0", count: 250) + "10 3 2 1 0 1 0\n"]
        for line in invalid {
            #expect(ProcessSample.parseLinuxStatm(line, pageSize: 4_096) == nil)
        }
    }

    /// A missing page size or byte multiplication overflow never wraps into a pass.
    @Test func invalidPageSizeAndOverflowStayUnavailable() {
        #expect(ProcessSample.parseLinuxStatm("10 3 2 1 0 1 0\n", pageSize: 0) == nil)
        let maximum = String(UInt64.max)
        #expect(ProcessSample.parseLinuxStatm(
            "\(maximum) \(maximum) 0 0 0 0 0\n", pageSize: 4_096) == nil)
        #expect(ProcessSample.checkedLinuxPeakRSS(peakKiB: UInt64.max,
            residentBytes: nil) == nil)
    }

    /// A later live read can raise the combined peak without changing Darwin sampling.
    @Test func laterResidentCannotExceedCombinedPeak() {
        #expect(ProcessSample.checkedLinuxPeakRSS(peakKiB: 1,
            residentBytes: 4_096) == 4_096)
        #expect(ProcessSample.checkedLinuxPeakRSS(peakKiB: 5,
            residentBytes: nil) == 5_120)
    }

    #if canImport(Glibc)
    /// Linux captures an actual current procfs gauge in addition to rusage peak.
    /// This leaf is absent on hosts that cannot execute the Linux branch.
    @Test func linuxCaptureExposesCurrentRSSWhenAvailable() {
        let sample = ProcessSample.capture()
        #expect(sample.residentBytes != nil)
        #expect(sample.residentBytes.map { $0 > 0 && $0 <= sample.peakRSSBytes } == true)
    }
    #endif
}
