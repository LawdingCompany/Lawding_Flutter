class ApiEndpoints {
  ApiEndpoints._();

  // Annual Leave Calculator
  static const String calculate = '/annual-leaves/calculate';

  // Feedback
  static const String submitFeedback = '/v1/feedback';

  // App Version
  static const String checkVersion = '/v1/app/version-check';

  // Dictionaries
  static const String dictionaries = '/v1/dictionaries';

  // Dictionary Search
  static const String dictionarySearch = '/v1/dictionaries/search';

  // Holidays
  static const String holidays = '/v1/holidays';

  // Auth
  static const String reissue = '/v1/auth/reissue';
  static const String logout = '/v1/auth/logout';

  // Calendar Events
  static const String calendarEvents = '/v1/calendar-events';

  // User
  static const String userMe = '/v1/users/me';
  static const String userProfile = '/v1/users/me/profile';
  static const String userDashboard = '/v1/users/me/dashboard';
  static const String leaveSummary = '/v1/users/me/leave-summary';
  static const String leavePolicy = '/v1/users/leave-policy';
  static const String leavePolicyMonthlyExpiry = '/v1/users/leave-policy/monthly-expiry';
  static const String leaveYearlyBalanceRemainingMinutes = '/v1/users/leave-yearly-balance/remaining-minutes';
  static const String leaveYearlyBalanceLatest = '/v1/users/leave-yearly-balance/latest';
  static const String leaveYearlyBalanceAccruals = '/v1/users/leave-yearly-balance/accruals';
  static const String leaveYearlyBalanceReset = '/v1/users/leave-yearly-balance/reset';
  static const String pendingAccruals = '/v1/users/leave-yearly-balance/pending-accruals';
  static String accrualConfirm(int accrualId) =>
      '/v1/users/leave-yearly-balance/accruals/$accrualId/confirm';
  static const String leaveSettlement = '/v1/users/leave-settlement';

  // Dashboard
  static const String leaveDashboard = '/v1/dashboard/leave';
}
