const form = document.getElementById('payment-form');
const confirmButton = document.getElementById('confirmButton');
const refreshButton = document.getElementById('refreshButton');
const statusBadge = document.getElementById('statusBadge');
const tranIdEl = document.getElementById('tranId');
const paymentStatusEl = document.getElementById('paymentStatus');
const amountSummaryEl = document.getElementById('amountSummary');
const lastCheckEl = document.getElementById('lastCheck');
const helperTextEl = document.getElementById('helperText');
const apiOutputEl = document.getElementById('apiOutput');
const openAbaLink = document.getElementById('openAbaLink');
const openCheckoutLink = document.getElementById('openCheckoutLink');

let currentTranId = '';
let pollTimer = null;

function setBadge(status, tone) {
  statusBadge.textContent = status;
  statusBadge.className = `status-badge ${tone}`;
}

function setLinks(data) {
  const deeplink = data?.abapay_deeplink || '';
  const checkoutUrl = data?.checkout_qr_url || '';

  openAbaLink.href = deeplink || '#';
  openCheckoutLink.href = checkoutUrl || '#';
  openAbaLink.classList.toggle('disabled', !deeplink);
  openCheckoutLink.classList.toggle('disabled', !checkoutUrl);
}

function stopPolling() {
  if (pollTimer) {
    window.clearInterval(pollTimer);
    pollTimer = null;
  }
}

function updateOutput(value) {
  apiOutputEl.textContent = JSON.stringify(value, null, 2);
}

function launchPaymentDestination(data) {
  const deeplink = data?.abapay_deeplink || '';
  const checkoutUrl = data?.checkout_qr_url || '';

  if (!deeplink && !checkoutUrl) {
    return;
  }

  if (!deeplink) {
    window.location.href = checkoutUrl;
    return;
  }

  window.location.href = deeplink;

  if (checkoutUrl) {
    window.setTimeout(() => {
      if (document.visibilityState === 'visible') {
        helperTextEl.textContent = 'ABA app did not open on this device, so the fallback PayWay checkout is opening now.';
        window.location.href = checkoutUrl;
      }
    }, 1400);
  }
}

async function fetchStatus(tranId, silent = false) {
  if (!tranId) {
    return;
  }

  const response = await fetch(`/api/status?tranId=${encodeURIComponent(tranId)}`);
  const data = await response.json();

  if (!response.ok) {
    throw new Error(data.error || 'Unable to check payment status.');
  }

  const paymentStatus = data?.data?.payment_status || 'UNKNOWN';
  const tone = paymentStatus === 'APPROVED' ? 'approved' : paymentStatus === 'PENDING' ? 'pending' : 'idle';
  paymentStatusEl.textContent = paymentStatus;
  setBadge(paymentStatus, tone);
  lastCheckEl.textContent = new Date().toLocaleTimeString();

  if (!silent) {
    updateOutput(data);
  }

  if (paymentStatus === 'APPROVED' || paymentStatus === 'DECLINED' || paymentStatus === 'CANCELLED' || paymentStatus === 'REFUNDED') {
    stopPolling();
  }
}

function beginPolling(tranId) {
  stopPolling();
  pollTimer = window.setInterval(() => {
    fetchStatus(tranId, true).catch((error) => {
      helperTextEl.textContent = error.message;
    });
  }, 4000);
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  confirmButton.disabled = true;
  refreshButton.disabled = true;
  helperTextEl.textContent = 'Creating PayWay transaction and preparing ABA redirect...';
  setBadge('Creating', 'pending');

  const payload = {
    itemName: document.getElementById('itemName').value,
    amount: Number(document.getElementById('amount').value),
    currency: document.getElementById('currency').value,
    firstName: document.getElementById('firstName').value,
    lastName: document.getElementById('lastName').value,
    email: document.getElementById('email').value,
    phone: document.getElementById('phone').value
  };

  try {
    const response = await fetch('/api/create-payment', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(payload)
    });

    const data = await response.json();
    if (!response.ok) {
      throw new Error(data.error || 'Unable to create payment.');
    }

    currentTranId = data?.status?.tran_id || data?.request_meta?.tran_id || '';
    tranIdEl.textContent = currentTranId || 'Unknown';
    amountSummaryEl.textContent = `${data?.request_meta?.amount || payload.amount} ${data?.request_meta?.currency || payload.currency}`;
    setLinks(data);
    updateOutput(data);
    refreshButton.disabled = !currentTranId;
    helperTextEl.textContent = 'Attempting to open ABA Mobile now. If nothing happens, use the fallback checkout link.';

    if (currentTranId) {
      await fetchStatus(currentTranId, true);
      beginPolling(currentTranId);
    }

    launchPaymentDestination(data);
  } catch (error) {
    helperTextEl.textContent = error.message;
    setBadge('Error', 'idle');
  } finally {
    confirmButton.disabled = false;
  }
});

refreshButton.addEventListener('click', async () => {
  if (!currentTranId) {
    return;
  }

  helperTextEl.textContent = 'Refreshing transaction status...';
  try {
    await fetchStatus(currentTranId);
    helperTextEl.textContent = 'Status refreshed.';
  } catch (error) {
    helperTextEl.textContent = error.message;
  }
});

openAbaLink.addEventListener('click', (event) => {
  if (openAbaLink.classList.contains('disabled')) {
    event.preventDefault();
  }
});

openCheckoutLink.addEventListener('click', (event) => {
  if (openCheckoutLink.classList.contains('disabled')) {
    event.preventDefault();
  }
});
