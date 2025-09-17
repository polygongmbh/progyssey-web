import fetch from 'node-fetch';
import nodemailer from 'nodemailer';

// Function to handle form submission and send transactional email via Listmonk
export async function submitToListmonk(req, res) {
    const { name, email, message } = req.body;

    const listmonkSubscriberUrl = process.env.LISTMONK_URL;
    const listmonkUsername = process.env.LISTMONK_USERNAME;
    const listmonkPassword = process.env.LISTMONK_PASSWORD;
    const listmonkBaseUrl = process.env.LISTMONK_BASE_URL;
    const listId = parseInt(process.env.LIST_ID, 10);

    const welcomeTemplateId = parseInt(process.env.PRESET_CAMPAIGN_ID, 10);
    const week1TemplateId = parseInt(process.env.TEMPLATE_ID_WEEK_1, 10);
    const week2TemplateId = parseInt(process.env.TEMPLATE_ID_WEEK_2, 10);
    const week3TemplateId = parseInt(process.env.TEMPLATE_ID_WEEK_3, 10);
    const week4TemplateId = parseInt(process.env.TEMPLATE_ID_WEEK_4, 10);
    // Admin notification recipients (comma or semicolon-separated)
    const adminRecipients = (process.env.ADMIN_NOTIFY_RECIPIENTS || '')
        .split(/[;,]/)
        .map((s) => s.trim())
        .filter(Boolean);

    // Encode username and password as base64
    const auth = Buffer.from(`${listmonkUsername}:${listmonkPassword}`).toString('base64');

    console.log(`Sending request to Listmonk with URL: ${listmonkSubscriberUrl}`);

    const payload = {
        email,
        name,
        lists: [listId],
        status: "enabled",
        fields: { message }
    };

    console.log('Sending subscriber to Listmonk with payload:', payload);

    async function fetchWithRetry(url, options, retries = 3) {
        for (let i = 0; i < retries; i++) {
            console.log(`Attempt ${i + 1} sending request to ${url}`);
            try {
                const res = await fetch(url, options);
                if (!res.ok) throw new Error(`HTTP ${res.status}`);
                return res;
            } catch (err) {
                console.log(`Attempt ${i + 1} failed: ${err}`);
                if (i === retries - 1) throw err;
                await new Promise(resolve => setTimeout(resolve, 500));
            }
        }
    }

    async function scheduleTransactionalEmails(email, name, message, auth, baseUrl) {
        const MAX_TIMEOUT_MS = 2147483647;

        const SCHEDULES = [
            { delayMs: 7 * 24 * 60 * 60 * 1000, templateId: week1TemplateId },  // 1 week
            { delayMs: 14 * 24 * 60 * 60 * 1000, templateId: week2TemplateId }, // 2 weeks
            { delayMs: 21 * 24 * 60 * 60 * 1000, templateId: week3TemplateId }, // 3 weeks
            {
                delayMs: Math.min(28 * 24 * 60 * 60 * 1000, MAX_TIMEOUT_MS),    // 4 weeks (capped)
                templateId: week4TemplateId
            }
        ];

        for (const { delayMs, templateId } of SCHEDULES) {
            setTimeout(async () => {
                const payload = {
                    template_id: templateId,
                    subscriber_emails: [email],
                    from_email: "Janek <janek@melonion.me>",
                    data: { name, message }
                };

                try {
                    const res = await fetch(`${baseUrl}/tx`, {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Basic ${auth}`
                        },
                        body: JSON.stringify(payload)
                    });

                    if (!res.ok) {
                        console.error(`Error sending email with template ${templateId}:`, await res.text());
                    } else {
                        console.log(`Email sent with template ${templateId}`);
                    }
                } catch (err) {
                    console.error(`Error dispatching scheduled email for template ${templateId}:`, err);
                }
            }, delayMs);
        }
    }

    try {
        // Add subscriber
        const response = await fetchWithRetry(listmonkSubscriberUrl, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': `Basic ${auth}`
            },
            body: JSON.stringify(payload),
        }, 12);

        if (!response.ok) {
            const errorBody = await response.text();
            throw new Error(`Listmonk API error: ${response.statusText}. Response body: ${errorBody}`);
        }

        const result = await response.json();
        console.log('Subscriber added successfully:', result);

        // Send welcome message immediately
        const transactionalUrl = `${listmonkBaseUrl}/tx`;
        const txPayload = {
            template_id: welcomeTemplateId,
            subscriber_emails: [email],
            from_email: "Janek <janek@melonion.me>",
            data: { name, message }
        };

        const txResponse = await fetchWithRetry(transactionalUrl, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': `Basic ${auth}`
            },
            body: JSON.stringify(txPayload)
        }, 12);

        if (!txResponse.ok) {
            const errorBody = await txResponse.text();
            throw new Error(`Listmonk TX error: ${txResponse.statusText}. ${errorBody}`);
        }

        const dispatchResult = await txResponse.json();
        console.log('Welcome email dispatched successfully:', dispatchResult);

        // Send admin notification about the new signup via SMTP (non-blocking)
        (async () => {
            try {
                if (!adminRecipients.length) {
                    console.warn('ADMIN_NOTIFY_RECIPIENTS not set; skipping admin notification.');
                    return;
                }

                const smtpHost = process.env.SMTP_HOST;
                const smtpPort = parseInt(process.env.SMTP_PORT || '587', 10);
                const smtpSecureEnv = String(process.env.SMTP_SECURE || '').toLowerCase();
                const smtpSecure = smtpSecureEnv === 'true' || smtpPort === 465; // heuristic
                const smtpUser = process.env.SMTP_USER;
                const smtpPass = process.env.SMTP_PASS;
                const smtpFrom = process.env.SMTP_FROM || 'Janek <janek@melonion.me>';

                if (!smtpHost) {
                    console.warn('SMTP_HOST not set; skipping admin notification.');
                    return;
                }

                const transporter = nodemailer.createTransport({
                    host: smtpHost,
                    port: smtpPort,
                    secure: smtpSecure,
                    auth: smtpUser && smtpPass ? { user: smtpUser, pass: smtpPass } : undefined,
                });

                const subject = `New Progyssey Traineeship signup: ${name || ''} <${email}>`;
                const text = [
                    'A new user has signed up to the program.',
                    '',
                    `Name: ${name || ''}`,
                    `Email: ${email}`,
                    `Message: ${message || ''}`,
                ].join('\n');
                const html = `
                    <div>
                      <p>A new user has signed up to the program.</p>
                      <ul>
                        <li><strong>Name:</strong> ${name || ''}</li>
                        <li><strong>Email:</strong> ${email}</li>
                        <li><strong>Message:</strong> ${message ? String(message).replace(/</g, '&lt;').replace(/>/g, '&gt;') : ''}</li>
                      </ul>
                    </div>`;

                const info = await transporter.sendMail({
                    from: smtpFrom,
                    to: adminRecipients.join(', '),
                    subject,
                    text,
                    html,
                });
                console.log('Admin notification email sent:', info && info.messageId ? info.messageId : 'ok');
            } catch (err) {
                console.error('Failed to send admin notification via SMTP:', err);
            }
        })();

        // Schedule the remaining follow-up emails
        await scheduleTransactionalEmails(email, name, message, auth, listmonkBaseUrl);

        res.status(200).json({ message: 'Subscription and emails scheduled successfully!', result });

    } catch (error) {
        console.error('Error submitting to Listmonk:', error);
        res.status(500).json({ message: 'Failed to submit to Listmonk', error: error.message });
    }
}
