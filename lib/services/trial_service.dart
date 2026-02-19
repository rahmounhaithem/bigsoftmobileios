import 'package:flutter/material.dart';
import 'device_security_service.dart';
import 'settings_service.dart';
import '../activation_screen.dart';

class TrialService {
  static const int trialDays = 3;

  /// Initializes the trial if it's the first run.
  /// Also checks for time tampering.
  static Future<void> initializeTrial() async {
    // 1. Check if already activated
    if (await SettingsService.isActivated()) return;

    // 2. Check for trial start date in secure storage
    DateTime? startDate = await DeviceSecurityService.getTrialStartDateSecurely();
    
    if (startDate == null) {
      // First time ever running the app (or first time after implementing trial)
      startDate = DateTime.now();
      await DeviceSecurityService.saveTrialStartDateSecurely(startDate);
      print("Trial initialized: Start date set to $startDate");
    }

    // 3. Anti-Tamper check: Update last run time
    DateTime now = DateTime.now();
    DateTime? lastRun = await DeviceSecurityService.getLastRunTimeSecurely();

    if (lastRun != null && now.isBefore(lastRun)) {
      print("CRITICAL: Time tampering detected!");
      // We could set a flag here or just let the trial expiry handle it 
      // since the days elapsed will be weird if they go back in time.
    }

    await DeviceSecurityService.saveLastRunTimeSecurely(now);
  }

  /// Checks if the trial is still active or if the app is activated.
  static Future<bool> isTrialActive() async {
    // 1. If activated, it's always active
    if (await SettingsService.isActivated()) return true;

    // 2. Check trial date
    DateTime? startDate = await DeviceSecurityService.getTrialStartDateSecurely();
    if (startDate == null) return true; // Shouldn't happen after initialization

    final now = DateTime.now();
    
    // 3. Time tampering check (Current time must be after StartDate AND after LastRunTime)
    DateTime? lastRun = await DeviceSecurityService.getLastRunTimeSecurely();
    
    if (now.isBefore(startDate)) {
      print("CRITICAL: Current time is before Trial Start Date - Tampering suspected.");
      return false; 
    }
    
    if (lastRun != null && now.isBefore(lastRun)) {
      print("CRITICAL: Current time is before Last Run Time - Tampering suspected.");
      return false;
    }

    final durationElapsed = now.difference(startDate);
    return durationElapsed.inDays < trialDays;
  }

  /// Checks trial status and shows dialog if expired, otherwise executes callback.
  static void checkTrialAndShowDialog(BuildContext context, VoidCallback onActive) async {
     final active = await isTrialActive();
     if (active) {
       onActive();
     } else {
       if (context.mounted) {
         showTrialExpiredDialog(context);
       }
     }
  }

  /// Gets the number of days remaining in the trial.
  static Future<int> getRemainingDays() async {
    if (await SettingsService.isActivated()) return trialDays;

    DateTime? startDate = await DeviceSecurityService.getTrialStartDateSecurely();
    if (startDate == null) return trialDays;

    final daysElapsed = DateTime.now().difference(startDate).inDays;
    final remaining = trialDays - daysElapsed;
    
    return remaining > 0 ? remaining : 0;
  }

  /// Gets the remaining time formatted as string (e.g., 2j 5h 20m 30s)
  static Future<String> getRemainingTimeFormatted() async {
    if (await SettingsService.isActivated()) return "";

    DateTime? startDate = await DeviceSecurityService.getTrialStartDateSecurely();
    if (startDate == null) return "${trialDays}j 0h 0m 0s";

    final now = DateTime.now();
    final trialDuration = Duration(days: trialDays);
    final expiryDate = startDate.add(trialDuration);
    final remaining = expiryDate.difference(now);

    if (remaining.isNegative) return "0j 0h 0m 0s";

    final days = remaining.inDays;
    final hours = remaining.inHours % 24;
    final minutes = remaining.inMinutes % 60;
    final seconds = remaining.inSeconds % 60;

    return "${days}j ${hours}h ${minutes}m ${seconds}s";
  }

  /// Shows an expiration dialog if trial is over.
  static void showTrialExpiredDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => WillPopScope(
        onWillPop: () async => false,
        child: AlertDialog(
          title: const Text(
            "انتهت الفترة التجريبية",
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
            textAlign: TextAlign.right,
          ),
          content: const Text(
            "لقد انتهت فترة الـ 3 أيام التجريبية، لتفعيل التطبيق اتصل على رقم الهاتف 0793916579",
            textAlign: TextAlign.right,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Close dialog
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const ActivationScreen())
                );
              },
              child: const Text("تفعيل الآن"),
            ),
          ],
        ),
      ),
    );
  }
}
