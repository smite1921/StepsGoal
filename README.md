# Steps Goal

A small SwiftUI iPhone app that reads step totals from Apple Health and calculates how many steps per remaining day are needed to finish a month with a 10,000-step daily average.

## Run it

1. Open `StepsGoal.xcodeproj` in Xcode.
2. Select an iPhone simulator for the interface preview, or a signed physical iPhone for Apple Health data.
3. On a physical iPhone, enable the HealthKit capability for the app’s signing team if Xcode asks for it.
4. Launch the app and tap **Connect Apple Health**.

HealthKit data is read locally and is not uploaded anywhere by this project.
