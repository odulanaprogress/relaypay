import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pinput/pinput.dart';
import 'package:intl/intl.dart';

class RiderVerificationScreen extends StatefulWidget {
  final String? relayLinkToken;
  const RiderVerificationScreen({super.key, this.relayLinkToken});

  @override
  State<RiderVerificationScreen> createState() => _RiderVerificationScreenState();
}

class _RiderVerificationScreenState extends State<RiderVerificationScreen> {
  final TextEditingController _pinController = TextEditingController();
  Map<String, dynamic>? _transactionData;
  DocumentReference? _transactionRef;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _fetchTransaction();
  }

  Future<void> _fetchTransaction() async {
    if (widget.relayLinkToken == null || widget.relayLinkToken!.isEmpty) {
      setState(() {
        _errorMessage = 'Invalid or missing relay link token.';
        _isLoading = false;
      });
      return;
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('transactions')
          .where('relay_link_token', isEqualTo: widget.relayLinkToken)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        setState(() {
          _transactionRef = snapshot.docs.first.reference;
          _transactionData = snapshot.docs.first.data();
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Transaction not found.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error fetching transaction: $e';
        _isLoading = false;
      });
    }
  }

  void _verifyPin() async {
    if (_transactionRef == null || _transactionData == null) return;
    
    final pin = _pinController.text.trim();
    if (pin.length != 4) return;

    setState(() => _isSubmitting = true);

    try {
      final data = _transactionData!;
      
      if (data['status'] != 'DISPATCHED' && data['status'] != 'DELIVERED') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaction is not ready for delivery.')));
        setState(() => _isSubmitting = false);
        return;
      }

      if (data['release_pin'] == pin) {
        await _transactionRef!.update({
          'status': 'COMPLETED',
          'delivered_at': FieldValue.serverTimestamp(),
          'completed_at': FieldValue.serverTimestamp(),
        });
        
        setState(() {
          _transactionData!['status'] = 'COMPLETED';
          _isSubmitting = false;
        });

        if (!mounted) return;
        _showSuccessDialog();
      } else {
        setState(() => _isSubmitting = false);
        _pinController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid PIN. Please try again.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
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
            const Icon(Icons.check_circle, color: Colors.green, size: 64),
            const SizedBox(height: 16),
            Text('Delivery Confirmed', style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 22)),
          ],
        ),
        content: Text(
          'The item has been successfully delivered and funds are being released to the seller.',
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

  void _raiseDispute() async {
    if (_transactionRef == null || _transactionData == null) return;
    
    setState(() => _isSubmitting = true);

    try {
      final data = _transactionData!;
      
      if (data['status'] == 'COMPLETED') {
        setState(() => _isSubmitting = false);
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Post-Payout Claim', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
            content: Text('Funds already released. Escalating to claims department.', style: GoogleFonts.inter()),
            actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
          ),
        );
        return;
      }
      
      await _transactionRef!.update({
        'status': 'DISPUTED',
        'dispute_flag': true,
      });

      setState(() {
        _transactionData!['status'] = 'DISPUTED';
        _isSubmitting = false;
      });

      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Column(
            children: [
              const Icon(Icons.warning_rounded, color: Colors.redAccent, size: 64),
              const SizedBox(height: 16),
              Text('Dispute Raised', style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 22)),
            ],
          ),
          content: Text('Transaction has been frozen and admin alerted for review.', textAlign: TextAlign.center, style: GoogleFonts.inter(color: Colors.grey[700])),
          actions: [
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Understood', style: GoogleFonts.inter(color: Colors.redAccent, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      setState(() => _isSubmitting = false);
      print("Error updating firestore: $e");
    }
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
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
              Text('Loading Hand-off...', style: GoogleFonts.inter(color: Colors.grey[600])),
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
    final buyerEmail = data['buyer_email'] ?? 'Buyer';
    final status = data['status'] ?? '';
    final isCompleted = status == 'COMPLETED';
    final isDisputed = status == 'DISPUTED';

    final defaultPinTheme = PinTheme(
      width: 60,
      height: 64,
      textStyle: GoogleFonts.inter(fontSize: 24, color: Colors.black87, fontWeight: FontWeight.w600),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border.all(color: Colors.grey[300]!),
        borderRadius: BorderRadius.circular(12),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: const Color(0xFF004D25), width: 2),
      borderRadius: BorderRadius.circular(12),
    );

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Relay Verification',
          style: GoogleFonts.inter(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Transaction Details Card
              Container(
                padding: const EdgeInsets.all(20),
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
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.shopping_bag_outlined, color: Color(0xFF004D25), size: 32),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      itemDescription,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      amount,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF004D25)),
                    ),
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Buyer', style: GoogleFonts.inter(color: Colors.grey[600], fontSize: 14)),
                        Text(buyerEmail, style: GoogleFonts.inter(color: Colors.black87, fontWeight: FontWeight.w500)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Status', style: GoogleFonts.inter(color: Colors.grey[600], fontSize: 14)),
                        _buildStatusBadge(status),
                      ],
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 48),
              
              if (!isCompleted && !isDisputed) ...[
                Text(
                  'Enter 4-Digit Release PIN',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ask the buyer for the PIN sent to them.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 24),
                
                Center(
                  child: Pinput(
                    controller: _pinController,
                    length: 4,
                    defaultPinTheme: defaultPinTheme,
                    focusedPinTheme: focusedPinTheme,
                    showCursor: true,
                    onCompleted: (pin) => _verifyPin(),
                  ),
                ),
                const SizedBox(height: 40),
                
                ElevatedButton(
                  onPressed: _isSubmitting ? null : _verifyPin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF004D25),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(
                          'Confirm & Release Funds',
                          style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _isSubmitting ? null : _raiseDispute,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Item Rejected / Raise Dispute',
                    style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              
              if (isCompleted)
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
                        'This transaction is complete.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.green[800]),
                      )
                    ],
                  ),
                ),

              if (isDisputed)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'This transaction is currently disputed.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.red[800]),
                      )
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    Color bgColor;

    switch (status.toUpperCase()) {
      case 'FUNDED':
        color = Colors.blue[700]!;
        bgColor = Colors.blue[50]!;
        break;
      case 'DISPATCHED':
        color = Colors.orange[700]!;
        bgColor = Colors.orange[50]!;
        break;
      case 'COMPLETED':
        color = Colors.teal[700]!;
        bgColor = Colors.teal[50]!;
        break;
      case 'DISPUTED':
        color = Colors.red[700]!;
        bgColor = Colors.red[50]!;
        break;
      default:
        color = Colors.grey[700]!;
        bgColor = Colors.grey[200]!;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: GoogleFonts.inter(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}
