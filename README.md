# PaceStep

<div align="center">
  <img src="docs/app-icon.png" alt="PaceStep app icon" width="112" />
  <h1>PaceStep</h1>
  <p><strong>A personal, vibe-coded iPhone step-tracking app.</strong></p>
  <p>I built PaceStep to make a 10K daily goal feel more actionable by showing today's progress, monthly pace, and the steps needed to stay on track.</p>
</div>

<p align="center">
  <img src="docs/iphone-17-pro.png" alt="PaceStep running on an iPhone 17 Pro" width="360" />
</p>

## What it does

- Tracks today's steps and progress toward a 10,000-step goal.
- Shows a balanced daily pace for finishing the month at a 10K average.
- Visualizes weekly progress from Sunday through Saturday.
- Breaks today into hourly activity.
- Shows monthly activity with goal-hit and below-goal colors.
- Supports pull-to-refresh, month navigation, and chart tooltips.
- Uses a live Core Motion estimate while HealthKit provides the confirmed step history.
- Includes a debug app icon/banner for Debug builds.

## Why I built it

This is a personal vibe-coded project: a small app I made for myself, iterated on through real use, and shaped around the questions I actually have while walking. It is intentionally focused on one thing—helping me understand whether I am on pace for the month without turning step tracking into a complicated fitness dashboard.

## Built with

- SwiftUI
- Swift Charts
- HealthKit
- Core Motion

## Run it

1. Open `StepsGoal.xcodeproj` in Xcode.
2. Select a signed physical iPhone for Apple Health data.
3. If Xcode asks, enable the HealthKit capability for the app's signing team.
4. Launch the app and allow Apple Health access.

Health and step data is read locally on the device and is not uploaded anywhere by this project. PaceStep is a personal tracker, not a medical or fitness service.

## Project status

PaceStep is an ongoing personal experiment. The code, UI, and calculations are intentionally evolving as I use the app and notice what makes the information easier to understand.

<div align="center">
  <hr />
  <img src="docs/smit-patel-logo.png" alt="Smit Patel logo" width="96" />
  <p><sub>Built and vibe-coded by Smit Patel</sub></p>
  <p><sub><a href="https://user-images.githubusercontent.com/43019533/95948979-b5815a00-0dbf-11eb-9d4b-6447b7d89340.png">Logo source</a></sub></p>
</div>
