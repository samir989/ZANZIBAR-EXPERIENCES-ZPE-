const express = require('express');
const cors = require('cors');
const path = require('path');
const fs = require('fs');
const { v4: uuidv4 } = require('uuid');
const config = require('./config');
const { body, validationResult } = require('express-validator');

const app = express();
app.use(cors());
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

// Create bookings directory if it doesn't exist
const bookingsDir = path.join(__dirname, 'bookings');
if (!fs.existsSync(bookingsDir)) {
    fs.mkdirSync(bookingsDir);
}

// Helper function to get payment amount based on service
function getPaymentAmount(service) {
    return config.booking.services[service]?.price || 100000;
}

// Helper function to validate date
function validateDate(dateString) {
    const date = new Date(dateString);
    const minDate = new Date();
    minDate.setDate(minDate.getDate() + config.booking.minimumDate);
    const maxDate = new Date();
    maxDate.setDate(maxDate.getDate() + config.booking.maximumDate);
    
    return date >= minDate && date <= maxDate;
}

// Booking validation middleware
const validateBooking = [
    body('name')
        .trim()
        .notEmpty()
        .withMessage('Name is required')
        .isLength({ min: 2 })
        .withMessage('Name must be at least 2 characters long'),
    
    body('email')
        .trim()
        .notEmpty()
        .withMessage('Email is required')
        .isEmail()
        .withMessage('Invalid email format'),
    
    body('phone')
        .trim()
        .notEmpty()
        .withMessage('Phone number is required')
        .matches(/^\+255\d{9}$/)
        .withMessage('Invalid phone number format'),
    
    body('service')
        .trim()
        .notEmpty()
        .withMessage('Service is required')
        .isIn(Object.keys(config.booking.services))
        .withMessage('Invalid service selected'),
    
    body('date')
        .trim()
        .notEmpty()
        .withMessage('Date is required')
        .custom(validateDate)
        .withMessage(`Date must be between ${config.booking.minimumDate} and ${config.booking.maximumDate} days from today`),
    
    body('time')
        .trim()
        .notEmpty()
        .withMessage('Time is required'),
    
    body('guests')
        .trim()
        .notEmpty()
        .withMessage('Number of guests is required')
        .isInt({ min: config.booking.minimumGuests, max: config.booking.maximumGuests })
        .withMessage(`Number of guests must be between ${config.booking.minimumGuests} and ${config.booking.maximumGuests}`)
];

// Booking endpoint with validation
app.post('/api/book', validateBooking, async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty()) {
        return res.status(400).json({
            success: false,
            message: 'Validation errors',
            errors: errors.array()
        });
    }

    try {
        const { name, email, phone, service, date, time, guests, message } = req.body;
        
        const bookingId = uuidv4();
        const bookingDate = new Date().toISOString();

        const booking = {
            id: bookingId,
            date: bookingDate,
            name,
            email,
            phone,
            service,
            date: date,
            time,
            guests,
            message,
            status: 'pending'
        };

        try {
            // Save booking to file
            const bookingFilePath = path.join(bookingsDir, `${bookingId}.json`);
            fs.writeFileSync(bookingFilePath, JSON.stringify(booking, null, 2));

            // Payment details
            const paymentDetails = {
                amount: getPaymentAmount(service),
                bankDetails: {
                    accountName: config.payment.bank.accountName,
                    accountNumber: config.payment.bank.accountNumber,
                    bankName: config.payment.bank.bankName,
                    branch: config.payment.bank.branch
                },
                mobileMoney: {
                    tigo: config.payment.mobileMoney.tigo,
                    halopay: config.payment.mobileMoney.halopay
                }
            };

            // Save payment details
            const bookingData = JSON.stringify({
                ...booking,
                paymentDetails
            });
            fs.writeFileSync(bookingFilePath, bookingData);

            // Create WhatsApp message URL
            const whatsappMessage = encodeURIComponent(`
                Thank you for your booking!
                Booking ID: ${bookingId}
                Service: ${service}
                Date: ${date}
                Time: ${time}
                Guests: ${guests}
                Please check your email for payment details.
                For any questions, contact us on WhatsApp at +255659811638
            `.trim());

           const whatsappUrl = `https://wa.me/${config.whatsapp.number}?text=${whatsappMessage}`;
 res.json({
                success: true,
                message: 'Booking request received successfully',
                bookingId,
                paymentDetails,
                whatsappUrl: whatsappUrl
            });

        } catch (error) {
            console.error('Error saving booking:', error);
            res.status(500).json({
                success: false,
                message: 'Error saving booking: ' + error.message
            });
        }
    } catch (error) {
        console.error('Error processing booking:', error);
        res.status(500).json({
            success: false,
            message: 'Error processing booking: ' + error.message
        });
    }
});

// Bookings endpoint
app.get('/api/bookings', (req, res) => {
    const bookingsDir = path.join(__dirname, 'bookings');
    const bookings = [];

    if (fs.existsSync(bookingsDir)) {
        const files = fs.readdirSync(bookingsDir);
        for (const file of files) {
            if (file.endsWith('.json')) {
                const filePath = path.join(bookingsDir, file);
                try {
                    const content = fs.readFileSync(filePath, 'utf8');
                    const booking = JSON.parse(content);
                    bookings.push(booking);
                } catch (err) {
                    console.error('Error reading booking file:', err);
                }
            }
        }
    }

    res.json(bookings);
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, '0.0.0.0', () => {
    console.log(`Server running on port ${PORT}`);
    console.log('Website is now live at [http://0.0.0.0](http://0.0.0.0):' + PORT);
});

// Error handling
app.use((err, req, res, next) => {
