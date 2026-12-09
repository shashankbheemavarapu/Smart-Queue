import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:smart_queue/theme/app_colors.dart';

class DigitalSmartTokenWalletScreen extends StatefulWidget {
  const DigitalSmartTokenWalletScreen({super.key});

  @override
  State<DigitalSmartTokenWalletScreen> createState() => _DigitalSmartTokenWalletScreenState();
}

class _DigitalSmartTokenWalletScreenState extends State<DigitalSmartTokenWalletScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.85);

  late final List<Map<String, dynamic>> _activeTokens = [
    {
      'id': 'TKN-001',
      'service': 'City Hospital',
      'queueType': 'General Consultation',
      'priority': 'High',
      'color': context.colors.error,
      'tokenNumber': 'A-42',
      'estimatedTime': '15 mins',
      'expiresIn': '00:45:00',
    },
    {
      'id': 'TKN-002',
      'service': 'RTO Office',
      'queueType': 'License Renewal',
      'priority': 'Medium',
      'color': context.colors.warning,
      'tokenNumber': 'R-12',
      'estimatedTime': '45 mins',
      'expiresIn': '01:30:00',
    },
    {
      'id': 'TKN-003',
      'service': 'Main Temple',
      'queueType': 'Special Darshan',
      'priority': 'Low',
      'color': context.colors.success,
      'tokenNumber': 'D-108',
      'estimatedTime': '5 mins',
      'expiresIn': '00:15:00',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text('Smart Wallet', style: TextStyle(color: context.colors.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: context.colors.textPrimary),
        actions: [
          IconButton(
            icon: Icon(Icons.add_circle_outline),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Placeholder: Add to Wallet')));
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Text(
              'Active Tokens',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.colors.textPrimary),
            ),
          ),
          SizedBox(
            height: 500,
            child: PageView.builder(
              controller: _pageController,
              itemCount: _activeTokens.length,
              itemBuilder: (context, index) {
                final token = _activeTokens[index];
                return _buildTokenCard(token);
              },
            ),
          ),
          const Spacer(),
          Center(
            child: TextButton.icon(
              onPressed: () {},
              icon: Icon(Icons.share, color: context.colors.primary),
              label: Text('Share Token', style: TextStyle(color: context.colors.primary)),
            ),
          ),
          SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildTokenCard(Map<String, dynamic> token) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        color: token['color'].withOpacity(0.1),
        boxShadow: [
          BoxShadow(
            color: token['color'].withOpacity(0.2),
            blurRadius: 30,
            offset: const Offset(0, 15),
          )
        ],
        border: Border.all(color: token['color'].withOpacity(0.3), width: 1.5),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: token['color'],
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(30), topRight: Radius.circular(30)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        token['service'],
                        style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        token['queueType'],
                        style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 14),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    token['priority'],
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                )
              ],
            ),
          ),
          // Body
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(bottomLeft: Radius.circular(32), bottomRight: Radius.circular(32)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Token Number', style: TextStyle(color: context.colors.textSecondary, fontSize: 14)),
                          Text(token['tokenNumber'], style: TextStyle(color: context.colors.textPrimary, fontSize: 36, fontWeight: FontWeight.w900)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Est. Wait Time', style: TextStyle(color: context.colors.textSecondary, fontSize: 14)),
                          Text(token['estimatedTime'], style: TextStyle(color: token['color'], fontSize: 24, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: 20),
                  // Animated QR Code wrapper
                  Hero(
                    tag: 'qr-${token['id']}',
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: const Duration(milliseconds: 800),
                      builder: (context, value, child) {
                        return Transform.scale(
                          scale: value,
                          child: Opacity(
                            opacity: value,
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            )
                          ],
                        ),
                        child: QrImageView(
                          data: token['id'],
                          version: QrVersions.auto,
                          size: 160.0,
                          eyeStyle: QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: token['color'],
                          ),
                          dataModuleStyle: QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.circle,
                            color: context.colors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.timer_outlined, size: 16, color: context.colors.textSecondary),
                      SizedBox(width: 8),
                      Text('Expires in ${token['expiresIn']}', style: TextStyle(color: context.colors.textSecondary)),
                    ],
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
