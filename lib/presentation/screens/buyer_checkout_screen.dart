import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class BuyerCheckoutScreen extends StatefulWidget {
  final String orderRef;
  const BuyerCheckoutScreen({super.key, required this.orderRef});

  @override
  State<BuyerCheckoutScreen> createState() => _BuyerCheckoutScreenState();
}

class _BuyerCheckoutScreenState extends State<BuyerCheckoutScreen> {
  Map<String, dynamic>? _transactionData;
  DocumentReference? _transactionRef;
  bool _isLoading = true;
  bool _isProcessingPayment = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _fetchTransaction();
  }

  Future<void> _fetchTransaction() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('transactions')
          .doc(widget.orderRef)
          .get();

      if (doc.exists) {
        setState(() {
          _transactionRef = doc.reference;
          _transactionData = doc.data();
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Checkout link is invalid or expired.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error loading checkout: $e';
        _isLoading = false;
      });
    }
  }

  void _processMockPayment() async {
    if (_transactionRef == null) return;
    
    setState(() => _isProcessingPayment = true);

    // Simulate Nomba processing time
    await Future.delayed(const Duration(seconds: 3));

    try {
      await _transactionRef!.update({
        'status': 'FUNDED',
        'paid_at': FieldValue.serverTimestamp(),
      });

      setState(() {
        _transactionData!['status'] = 'FUNDED';
        _isProcessingPayment = false;
      });

      if (!mounted) return;
      _showSuccessDialog();
    } catch (e) {
      setState(() => _isProcessingPayment = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error processing payment: $e')));
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          children: [
            const Icon(Icons.shield, color: Colors.green, size: 64),
            const SizedBox(height: 16),
            Text('Payment Secured', style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 22)),
          ],
        ),
        content: Text(
          'Your funds are now held safely in escrow.\n\nThe seller will be notified to dispatch your item. Your PIN is ${_transactionData!['release_pin']}. Only share it when you receive the item.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 14, color: Colors.grey[700]),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF004D25),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text('Done', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Color(0xFF004D25)),
              const SizedBox(height: 16),
              Text('Loading Checkout...', style: GoogleFonts.inter(color: Colors.grey[600])),
            ],
          ),
        ),
      );
    }

    if (_errorMessage.isNotEmpty) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.redAccent),
                const SizedBox(height: 16),
                Text(_errorMessage, textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 16, color: Colors.grey[800])),
              ],
            ),
          ),
        ),
      );
    }

    final data = _transactionData!;
    final amountKobo = data['amount_kobo'] ?? 0;
    final amountVal = (amountKobo / 100).toStringAsFixed(2);
    final amount = '₦$amountVal';
    final itemDescription = data['item_description'] ?? 'Item';
    final status = data['status'] ?? '';
    final isFunded = status != 'PENDING_PAYMENT';

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'RelayPay Checkout',
          style: GoogleFonts.inter(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text('You are paying for', style: GoogleFonts.inter(color: Colors.grey[600], fontSize: 14)),
                    const SizedBox(height: 8),
                    Text(
                      itemDescription,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green[100]!),
                      ),
                      child: Column(
                        children: [
                          Text('Amount Due', style: GoogleFonts.inter(color: Colors.green[800], fontSize: 14)),
                          const SizedBox(height: 4),
                          Text(
                            amount,
                            style: GoogleFonts.inter(fontSize: 32, fontWeight: FontWeight.w800, color: const Color(0xFF004D25)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Icon(Icons.shield_outlined, color: Colors.green, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Funds are held securely in escrow until you receive and verify the item.',
                            style: GoogleFonts.inter(color: Colors.grey[700], fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              
              if (isFunded)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.green[50],
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green[200]!),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.check_circle_outline, color: Colors.green, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'Payment successful.\nWaiting for seller to dispatch.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.green[800]),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Your Release PIN is: ${data['release_pin']}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.black),
                      ),
                    ],
                  ),
                )
              else
                ElevatedButton(
                  onPressed: _isProcessingPayment ? null : _processMockPayment,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF004D25),
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isProcessingPayment
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.lock_outline, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Pay Securely with Nomba',
                              style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
