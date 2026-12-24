# PaceStep

> A vibe-coded iPhone step tracker I built to keep myself moving toward a 10K daily average.

PaceStep turns Apple Health step data into a simple daily and monthly progress view. It shows how many steps I have walked, how many remain for today’s goal, and the balanced pace needed to finish the month at a 10,000-step average.

## What it does

- Tracks today’s steps and progress toward 10,000.
- Calculates a balanced monthly pace.
- Shows weekly progress from Sunday through Saturday.
- Displays hourly activity for today.
- Shows monthly activity as a goal-colored bar chart.
- Supports pull-to-refresh and left/right month navigation.
- Includes live Core Motion updates with HealthKit reconciliation.
- Includes a debug app icon/banner for Debug builds.

## Tech

- SwiftUI
- Swift Charts
- HealthKit
- Core Motion

This is a personal, vibe-coded project built for experimentation and everyday use. It is not a medical or fitness tracking service.

## Run it

1. Open `StepsGoal.xcodeproj` in Xcode.
2. Select a signed physical iPhone for Apple Health data.
3. If Xcode asks, enable the HealthKit capability for the app’s signing team.
4. Launch the app and allow Apple Health access.

Health and step data is read locally on the device and is not uploaded anywhere by this project.
