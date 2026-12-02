import Foundation
import UserNotifications

enum ReminderManager {
    static func syncReminders(state: CompanionSharedState) async -> String? {
        let center = UNUserNotificationCenter.current()
        let anyOn = state.reminderWater || state.reminderBreak || state.reminderFood || state.reminderLateNight
        center.removePendingNotificationRequests(withIdentifiers: [
            "pc_water_1", "pc_water_2", "pc_water_3", "pc_water_4",
            "pc_break_1", "pc_break_2", "pc_break_3",
            "pc_food_1", "pc_food_2", "pc_3am"
        ])
        guard anyOn else { return "Reminders turned off." }

        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return "Enable Notifications for PocketClicker in iOS Settings to receive reminders." }

        let bank = CompanionStore.shared.loadDialogueBank()

        func scheduleDaily(id: String, hour: Int, minute: Int, title: String, body: String) {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            var comps = DateComponents()
            comps.hour = hour
            comps.minute = minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }

        if state.reminderWater {
            let chazLine = bank?.chaz["remWater"]?.randomElement() ?? "Water time! That's dog law!"
            let rileyLine = bank?.riley["remWater"]?.randomElement() ?? "Drink some water. Your mouth's gotta be dry by now."
            scheduleDaily(id: "pc_water_1", hour: 11, minute: 0, title: "Chaz", body: chazLine)
            scheduleDaily(id: "pc_water_2", hour: 14, minute: 30, title: "Riley", body: rileyLine)
            scheduleDaily(id: "pc_water_3", hour: 18, minute: 0, title: "Chaz", body: "Hey! Water check! Go take a sip!")
            scheduleDaily(id: "pc_water_4", hour: 21, minute: 30, title: "Riley", body: "Seriously, take a sip of water.")
        }

        if state.reminderBreak {
            let chazBreak = bank?.chaz["remBreak"]?.randomElement() ?? "Hey, break time! Stand up and stretch!"
            let rileyBreak = bank?.riley["remBreak"]?.randomElement() ?? "Give your eyes a break from the screen."
            scheduleDaily(id: "pc_break_1", hour: 13, minute: 30, title: "Chaz", body: chazBreak)
            scheduleDaily(id: "pc_break_2", hour: 17, minute: 0, title: "Riley", body: rileyBreak)
            scheduleDaily(id: "pc_break_3", hour: 20, minute: 30, title: "Chaz", body: "Stretch your back a little! Everything'll still be here.")
        }

        if state.reminderFood {
            let chazEat = bank?.chaz["remEat"]?.randomElement() ?? "Food check! Go grab something real to eat!"
            let rileyEat = bank?.riley["remEat"]?.randomElement() ?? "You skipped food again, didn't you. Grab an actual meal."
            scheduleDaily(id: "pc_food_1", hour: 12, minute: 45, title: "Chaz", body: chazEat)
            scheduleDaily(id: "pc_food_2", hour: 18, minute: 45, title: "Riley", body: rileyEat)
        }

        if state.reminderLateNight {
            let riley3am = bank?.riley["time3AM"]?.randomElement() ?? "...it's 3 AM. You're gonna end up with eye bags worse than mine."
            scheduleDaily(id: "pc_3am", hour: 2, minute: 55, title: "Riley", body: riley3am)
        }

        return "Chaz & Riley reminders updated!"
    }
}
