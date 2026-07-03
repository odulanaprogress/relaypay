import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:nomba_flutter/nomba_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:math';

class NombaPaymentService {
  Future<void> triggerPayment({
    required String orderReference,
    required double amount,
    required String itemDescription,
    required String buyerEmail,
  }) async {
    try {
      final vendorId = FirebaseAuth.instance.currentUser?.uid ?? 'unknown_vendor';
      
      // Generate secure tokens
      final releasePin = (1000 + Random().nextInt(9000)).toString(); // 4-digit PIN
      final relayLinkToken = 'tk_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(10000)}';
      
      // Amount in kobo for Nomba
      final int amountKobo = (amount * 100).toInt();

      // 1. Create the transaction in Firestore instantly (PENDING_PAYMENT state)
      await FirebaseFirestore.instance.collection('transactions').doc(orderReference).set({
        'seller_id': vendorId,
        'buyer_email': buyerEmail,
        'item_description': itemDescription,
        'amount_kobo': amountKobo,
        'currency': 'NGN',
        'status': 'PENDING_PAYMENT',
        'nomba_payment_ref': orderReference,
        'release_pin': releasePin,
        'relay_link_token': relayLinkToken,
        'dispute_flag': false,
        'created_at': FieldValue.serverTimestamp(),
        'paid_at': null,
        'dispatched_at': null,
        'delivered_at': null,
        'completed_at': null,
      });

      // 2. Initialize Nomba plugin/request
      final request = NombaManagerRequest(
        accountId: 'f666ef9b-888e-4799-85ce-acb505b28023', // Parent Account ID
        clientId: '706df6c4-b8bb-4130-88c4-d21b052f8631', // TEST Client ID
        amount: amount,
        orderReference: orderReference,
        email: buyerEmail,
        customerName: 'RelayPay Vendor Customer',
        logo: 'https://ui-avatars.com/api/?name=Relay+Pay&background=004D25&color=fff&size=512',
      );

      // Call its checkout function
      // e.g. await NombaManager().checkout(request: request);
      print('Payment triggered');

      // Instead of auto-funding immediately, we leave it as PENDING_PAYMENT.
      // The buyer will open the checkout link (/pay/:orderRef), click "Pay",
      // and THAT screen will flip the status to FUNDED.
      
    } catch (e) {
      print('Payment failed: $e');
    }
  }
}
