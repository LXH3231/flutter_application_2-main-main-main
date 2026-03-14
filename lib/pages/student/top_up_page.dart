// Path: lib/pages/student/top_up_page.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/user_provider.dart';
import '../../services/api_service.dart';

class TopUpPage extends StatefulWidget {
  const TopUpPage({super.key});

  @override
  State<TopUpPage> createState() => _TopUpPageState();
}

class _TopUpPageState extends State<TopUpPage> {
  bool _isProcessing = false; 
  List _history = [];
  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  // 載入交易歷史紀錄
  Future<void> _loadHistory() async {
    final user = Provider.of<UserProvider>(context, listen: false);
    if (user.mId.isNotEmpty) {
      final data = await ApiService.getACoinHistory(user.mId);
      if (mounted) {
        setState(() {
          _history = data;
          _isLoadingHistory = false;
        });
      }
    }
  }

  // 真實購買邏輯
  Future<void> _handlePurchase(String mId, double amountCoins, String priceLabel) async {
    if (_isProcessing) return;

    bool confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Purchase"),
        content: Text("Are you sure you want to pay $priceLabel for ${amountCoins.toStringAsFixed(0)} ACoin?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true), 
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1), foregroundColor: Colors.white),
            child: const Text("Pay")
          ),
        ],
      ),
    ) ?? false;

    if (!confirm || !mounted) return;

    setState(() => _isProcessing = true);

    // 呼叫 API 寫入資料庫
    bool success = await ApiService.buyACoin(mId, amountCoins);

    if (mounted) {
      setState(() => _isProcessing = false);
      if (success) {
        // 更新餘額與歷史紀錄
        await Provider.of<UserProvider>(context, listen: false).refreshBalance();
        _loadHistory(); 
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Successfully added ${amountCoins.toStringAsFixed(0)} ACoin!"), backgroundColor: Colors.green),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Purchase failed. Please try again."), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = Provider.of<UserProvider>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FE),
      appBar: AppBar(
        title: const Text("ACoin Center"),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () async {
              await userProvider.refreshBalance();
              await _loadHistory();
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 頂部餘額顯示
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: Colors.amber.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.monetization_on_rounded, size: 60, color: Colors.amber),
                        ),
                        const SizedBox(height: 16),
                        const Text("Current Balance", style: TextStyle(fontSize: 16, color: Colors.grey)),
                        Text(
                          userProvider.balance.toStringAsFixed(0),
                          style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 40),
                  const Text("Top Up Packages", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),

                  // 📊 儲值選項
                  Row(
                    children: [
                      Expanded(child: _buildPriceCard(userProvider.mId, "100 ACoin", "HK\$ 10", 100, Colors.orange)),
                      const SizedBox(width: 16),
                      Expanded(child: _buildPriceCard(userProvider.mId, "500 ACoin", "HK\$ 45", 500, Colors.blue)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildPriceCard(userProvider.mId, "1000 ACoin", "HK\$ 80", 1000, Colors.purple, isLarge: true),

                  const SizedBox(height: 40),
                  const Text("Transaction History", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  
                  // 歷史紀錄列表
                  _isLoadingHistory 
                    ? const Center(child: CircularProgressIndicator())
                    : _history.isEmpty 
                      ? const Center(child: Padding(padding: EdgeInsets.all(20), child: Text("No transactions yet.", style: TextStyle(color: Colors.grey))))
                      : ListView.builder(
                          shrinkWrap: true, 
                          physics: const NeverScrollableScrollPhysics(), 
                          itemCount: _history.length,
                          itemBuilder: (ctx, i) {
                            final item = _history[i];
                            final val = double.tryParse(item['transValue'].toString()) ?? 0;
                            final isIncome = val > 0;
                            return Card(
                              elevation: 1,
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isIncome ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                                  child: Icon(isIncome ? Icons.arrow_downward : Icons.arrow_upward, color: isIncome ? Colors.green : Colors.red),
                                ),
                                title: Text(item['description'] ?? 'Transaction', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(item['transDate'] ?? ''),
                                trailing: Text(
                                  "${isIncome ? '+' : ''}${val.toStringAsFixed(0)}", 
                                  style: TextStyle(color: isIncome ? Colors.green : Colors.red, fontWeight: FontWeight.bold, fontSize: 16)
                                ),
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),
          ),
          
          // 載入中遮罩
          if (_isProcessing)
            Container(
              color: Colors.black.withOpacity(0.3),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  // ✅ 修復了 overflow 錯誤的卡片 Widget
  Widget _buildPriceCard(String mId, String label, String priceLabel, double amount, Color color, {bool isLarge = false}) {
    return GestureDetector(
      onTap: () => _handlePurchase(mId, amount, priceLabel),
      child: Container(
        height: isLarge ? 100 : 160,
        padding: const EdgeInsets.all(16), // 稍微縮減 Padding 給小螢幕更多空間
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.3), width: 2),
          boxShadow: [BoxShadow(color: color.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 5))],
        ),
        child: isLarge 
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 1. 使用 Expanded 包裹，讓文字不會超出邊界
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 2. 使用 FittedBox 自動縮小字體
                      FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color))),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: Text("Best Value (Save 20%)", style: TextStyle(fontSize: 12, color: Colors.grey[600]))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
                  child: Text(priceLabel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.monetization_on, size: 40, color: color),
                const Spacer(),
                FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                const SizedBox(height: 8),
                FittedBox(fit: BoxFit.scaleDown, child: Text(priceLabel, style: TextStyle(fontSize: 16, color: Colors.grey[700], fontWeight: FontWeight.w500))),
              ],
            ),
      ),
    );
  }
}
