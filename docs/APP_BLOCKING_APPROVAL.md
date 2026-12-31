# Family Controls (Distribution) request

Form: <https://developer.apple.com/contact/request/family-controls-distribution> (sign in as Account Holder). Send it twice.

## Request 1

**App name:** Litmus

**Bundle ID:** `dev.Mohith.Litmus`

**How the app uses Family Controls:**

```
Litmus is a study app for students in Classes 6-10. Students can optionally block distracting apps while their own focus timer runs. They allow Screen Time access (individual authorization) and pick apps, categories and websites in Apple's FamilyActivityPicker. ManagedSettings shields them when the timer starts and clears the shield when it ends. DeviceActivity schedules the end so it happens even if Litmus is closed. An optional Strict Mode (off by default) prevents ending the timer early; removing Screen Time access always releases it. No Screen Time data is collected or sent anywhere: the selection stays on the device as Apple's opaque tokens.
```

## Request 2

**App name:** Litmus

**Bundle ID:** `dev.Mohith.Litmus.LitmusShieldMonitor`

**How the app uses Family Controls:**

```
This is the Device Activity Monitor extension of Litmus (dev.Mohith.Litmus). Its only job is to clear the app shield when the student's focus timer ends, so apps do not stay blocked if Litmus has been closed. It reads no usage data, shows no interface and uses no network.
```

## Also add to your website's privacy policy

```
App blocking (optional): if you turn it on, you choose which apps and websites to block while your focus timer runs. Apple gives Litmus only anonymous tokens for your choice, so we cannot see which apps you picked. The choice stays on your device and is never sent to us or included in the iCloud backup. You can turn it off in Litmus or remove Screen Time access in Settings at any time.
```
