// lib/providers/user_provider.dart

import 'package:flutter/material.dart';
import '../services/local_storage.dart';
import '../services/api_service.dart';

class UserProvider extends ChangeNotifier {
  // ✅ 1. 加入所有需要的變數
  String _mId = '';
  String _fName = '';
  String _nName = '';
  String _email = '';
  String _mType = '';
  String _tel = '';
  String _address = '';
  double _balance = 0.0;
  bool _isLoggedIn = false;

  // 2. 提供 Getter 讓其他頁面可以讀取
  String get mId => _mId;
  String get fName => _fName;
  String get nName => _nName;
  String get email => _email;
  String get mType => _mType;
  String get tel => _tel;
  String get address => _address;
  double get balance => _balance;
  bool get isLoggedIn => _isLoggedIn;

  UserProvider() {
    loadUser(); // 初始化時自動載入使用者資料
  }

  // ✅ 3. 更新 loadUser 方法，讓它讀取所有欄位
  Future<void> loadUser() async {
    final userInfo = await LocalStorage.getUserInfo();
    if (userInfo.isNotEmpty) {
      _mId = userInfo['mId'] ?? '';
      _fName = userInfo['fName'] ?? '';
      _nName = userInfo['nName'] ?? '';
      _email = userInfo['email'] ?? '';
      _mType = userInfo['mType'] ?? '';
      _tel = userInfo['tel']?.toString() ?? ''; // 轉為 String
      _address = userInfo['address'] ?? '';
      _isLoggedIn = true;
      
      // 登入後，馬上去 API 獲取最新的錢包餘額
      if (_mId.isNotEmpty) {
        await refreshBalance();
      }
    } else {
      _isLoggedIn = false;
    }
    notifyListeners(); // 通知所有監聽此 Provider 的 Widget 更新畫面
  }

  // ✅ 4. 更新 refreshBalance 方法，確保 mId 存在
  Future<void> refreshBalance() async {
    if (_mId.isNotEmpty) {
      _balance = await ApiService.getWalletBalance(_mId);
      notifyListeners();
    }
  }

  // 登出
  Future<void> logout() async {
    await LocalStorage.logout();
    _mId = '';
    _fName = '';
    _nName = '';
    _email = '';
    _mType = '';
    _tel = '';
    _address = '';
    _balance = 0.0;
    _isLoggedIn = false;
    notifyListeners();
  }
}
