const { onRequest } = require("firebase-functions/v2/https");
const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
const crypto = require("crypto");

admin.initializeApp();

exports.nombaWebhook = onRequest(async (req, res) => {
  // Nomba sends a POST request with the event payload
  if (req.method !== 'POST') {
    res.status(405).send('Method Not Allowed');
    return;
  }

  const signature = req.headers['nomba-signature'] || req.headers['nomba-sig-value'];
  const secret = 'NombaHackathon2026';

  if (!signature) {
    console.error('Missing nomba-signature header');
    res.status(400).send('Missing signature');
    return;
  }

  // Calculate HMAC-SHA256 using the raw request body
  const expectedSignatureHex = crypto.createHmac('sha256', secret).update(req.rawBody).digest('hex');
  const expectedSignatureB64 = crypto.createHmac('sha256', secret).update(req.rawBody).digest('base64');

  if (signature !== expectedSignatureHex && signature !== expectedSignatureB64) {
    console.error('Invalid webhook signature. Received:', signature);
    res.status(401).send('Invalid signature');
    return;
  }

  const payload = req.body;

  try {
    // Check if the event type is payment_success
    if (payload && payload.type === 'payment_success') {
      // Extract the orderReference (handle potential nesting depending on Nomba's payload structure)
      const orderReference = payload.data?.orderReference || payload.orderReference;

      if (orderReference) {
        const db = admin.firestore();
        const transactionsRef = db.collection('transactions');
        
        // Query the transactions collection for the document matching the reference
        const snapshot = await transactionsRef.where('nomba_payment_ref', '==', orderReference).get();

        if (!snapshot.empty) {
          const batch = db.batch();
          snapshot.forEach((doc) => {
            // Update its status field to FUNDED and set paid_at to the current server timestamp
            batch.update(doc.ref, {
              status: 'FUNDED',
              paid_at: admin.firestore.FieldValue.serverTimestamp()
            });
          });
          
          await batch.commit();
          console.log(`Successfully updated transaction ${orderReference} to FUNDED`);
        } else {
          console.log(`Transaction with orderReference ${orderReference} not found.`);
        }
      } else {
        console.warn('Payload received without an orderReference.');
      }
    } else {
      console.log('Received non-payment_success event:', payload.type);
    }
    
    // Make sure to return a 200 OK status to Nomba immediately. 
    // We do it here to gracefully end the function execution.
    res.status(200).send('Webhook processed successfully');
  } catch (error) {
    console.error('Error processing Nomba webhook:', error);
    // Still return 200 so Nomba doesn't unnecessarily retry a malformed webhook or bad request,
    // depending on webhook retry policies.
    res.status(200).send('Webhook processed with error');
  }
});

exports.processPayout = onDocumentUpdated("transactions/{transactionId}", async (event) => {
  const newValue = event.data.after.data();
  const previousValue = event.data.before.data();

  // Check if status changed from FUNDED (or DISPATCHED/DELIVERED) to COMPLETED
  if (previousValue.status !== 'COMPLETED' && newValue.status === 'COMPLETED') {
    console.log(`Transaction ${event.params.transactionId} completed. Initiating payout.`);

    const amountKobo = newValue.amount_kobo;
    
    // In a real app we fetch the seller's nomba_account_id from the users collection
    // For MVP, we'll try to read it from transaction or fallback to a dummy if needed
    // The instructions say it's in the users collection:
    // users: { email, business_name, role, [bank]_account_id, dispute_count, created_at }
    
    if (!amountKobo) {
      console.error('Missing amount_kobo in transaction document.');
      return null;
    }

    const sellerId = newValue.seller_id;
    let vendorAccountId = 'dummy_account_id'; // Default dummy for hackathon if not found

    try {
      if (sellerId) {
        const userDoc = await admin.firestore().collection('users').doc(sellerId).get();
        if (userDoc.exists && userDoc.data().nomba_account_id) {
          vendorAccountId = userDoc.data().nomba_account_id;
        }
      }

      // Make HTTP POST request to Nomba Transfers API
      const response = await fetch('https://api.nomba.com/v1/transfers', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer k8UobYk3APgOoxUnNL7VpuxzwTsH4LsXtydfjcHs8RH0YISBB4OMqJsaafG+U8fWETu9YZ96bNXE+DelCDuMPw==', // TEST Private key
          'accountId': 'f666ef9b-888e-4799-85ce-acb505b28023' // Parent Account ID
        },
        body: JSON.stringify({
          amount: amountKobo,
          accountNumber: vendorAccountId,
          bankCode: "000000", // Dummy bank code
          currency: "NGN",
          narration: `Payout for transaction ${event.params.transactionId}`
        })
      });

      if (response.ok) {
        const responseData = await response.json();
        console.log(`Payout successful for transaction ${event.params.transactionId}:`, responseData);
      } else {
        const errorText = await response.text();
        console.error(`Payout failed for transaction ${event.params.transactionId}. Status: ${response.status}. Error:`, errorText);
      }
    } catch (error) {
      console.error(`Exception during payout for transaction ${event.params.transactionId}:`, error);
    }
  }

  return null;
});
