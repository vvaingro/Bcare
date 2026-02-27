# Technical Specification Report: BCare Battery Monitor & Reporting

## 1. Executive Summary
This report details the findings from a code analysis of the `BCare` application, focusing on memory management, data accuracy, and reporting capabilities. It outlines a comprehensive plan to resolve memory leaks in unmanaged Core Foundation code, improve the architecture for testability, and enhance the reliability of battery health and consumption reports.

## 2. Identified Issues & Proposed Solutions

### 2.1. Memory Management (Critical)
**Location:** `BCare/BCare/Core/BatteryMonitor.swift` -> `readIOHIDTemperature()`

**Issue:**
The function uses Core Foundation APIs (`IOHIDEventSystemClientCreate`, `IOHIDEventSystemClientCopyServices`, `IOHIDServiceClientCopyEvent`) which follow the "Create Rule" or "Copy Rule". These functions return objects with a retain count of +1. The current implementation does not release these objects, leading to memory leaks every time `readIOHIDTemperature()` is called (which happens frequently).

**Proposed Solution:**
Explicitly release these objects using `CFRelease()` or use `Unmanaged<T>.takeRetainedValue()` where appropriate.

**Code Change Example:**
```swift
// Current (Leaky)
let client = clientCreate(kCFAllocatorDefault)
let services = clientCopyServs(client)

// Proposed (Fixed)
let client = clientCreate(kCFAllocatorDefault)
defer { CFRelease(client) } // Ensure release

let servicesRef = clientCopyServs(client)
defer { CFRelease(servicesRef) } // Ensure release
let services = servicesRef as NSArray // Bridge to Swift array for easier handling
```

### 2.2. Architecture & Testability
**Location:** `BCare/BCare/Core/BatteryMonitor.swift`

**Issue:**
The `refresh()` method tightly couples data fetching (IOKit calls) with data parsing (logic to convert dictionary to `BatteryState`). This makes it impossible to write unit tests for the parsing logic without mocking the entire IOKit layer or running on specific hardware.

**Proposed Solution:**
Refactor the parsing logic into a pure static function or a separate helper struct. This isolates the "business logic" of interpreting battery data from the side effects of reading it.

**Refactoring Plan:**
1.  Create a `BatteryDataParser` struct or static method.
2.  Move the logic from `refresh()` that converts `[String: Any]` to `BatteryState` into this new component.

**Code Structure:**
```swift
struct BatteryDataParser {
    static func parse(from info: [String: Any], temperatureOverride: Double? = nil) -> BatteryState {
        var state = BatteryState()
        // ... extraction logic ...
        return state
    }
}
```

### 2.3. Data Accuracy & Calculations
**Location:** `BCare/BCare/Core/BatteryMonitor.swift`

**Issues:**
1.  **Health Percentage:** The current fallback of `100.0` when data is missing might be misleading.
2.  **Time Remaining (`minutesForFivePercentChange`):** The logic relies on a simple linear projection over a short history window (10 samples). This can be noisy.

**Proposed Solution:**
1.  **Health:** If `DesignCapacity` is missing or invalid, consider returning `nil` or a specific error state rather than a fake `100%`.
2.  **Time Estimation:** Implement a weighted moving average or a longer history buffer in `BatteryMonitor` to smooth out instant fluctuations in wattage before calculating the time remaining.

### 2.4. Reporting & Data Aggregation
**Location:** `BCare/BCare/Features/Reports/ReportsViewModel.swift`

**Issues:**
1.  **Heatmap Generation:** The logic `let normalizedDay = weekday == 1 ? 7 : weekday - 1` assumes specific calendar settings (Sunday=1). This might break in other locales.
2.  **Averages:** Simple arithmetic means are used. For power consumption, a time-weighted average would be more accurate if sampling intervals vary.
3.  **PDF Export:** The current implementation relies on `cupsfilter` or raw HTML saving, which is fragile and may not work on all user setups.

**Proposed Solution:**
1.  **Calendar Safety:** Use `Calendar.current.component(.weekday, ...)` but handle locale-specific first usage properly or standardize on ISO8601 (Monday=1) for internal storage.
2.  **Robust Math:** Handle division by zero explicitly in all average calculations.
3.  **Better PDF:** Use `PDFKit` to render a SwiftUI view or a proper HTML template into a PDF context, ensuring a consistent look and feel.

## 3. Testing Strategy

### 3.1. Unit Tests (New)
Create a new test file `BCareTests/BatteryParsingTests.swift`.

**Test Cases:**
1.  **Standard Data:** Feed a dictionary with standard values (Capacity, Voltage, Amperage) and assert `BatteryState` properties are correct.
2.  **Edge Cases:**
    - `CurrentCapacity` > `MaxCapacity` (should clamp to 100%).
    - Negative `InstantAmperage` (should indicate discharging).
    - Missing `DesignCapacity` (verify fallback behavior).
3.  **Temperature Parsing:** Verify conversion from 1/100th Celsius to Celsius.

### 3.2. Integration/Logic Tests
**Location:** `BCareTests/ReportsTests.swift`

**Test Cases:**
1.  **Aggregation:** Create a set of `BatterySnapshot` mock objects and verify that `ReportsViewModel` correctly calculates the daily average.
2.  **Empty State:** Verify `ReportsViewModel` handles empty datasets without crashing (division by zero protection).

## 4. Implementation Checklist

- [ ] **Fix Memory Leaks**: Apply `CFRelease`/`Unmanaged` fixes in `BatteryMonitor.swift`.
- [ ] **Refactor Parser**: Extract `BatteryDataParser` struct.
- [ ] **Add Unit Tests**: Write `BatteryParsingTests` covering the extracted logic.
- [ ] **Improve Reports**: Fix calendar logic and average calculations in `ReportsViewModel`.
- [ ] **Enhance Export**: Replace `cupsfilter` with `PDFKit` based generation.
