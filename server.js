const express = require('express');
const path = require('path');
const fs = require('fs');
const { v4: uuidv4 } = require('uuid');
const { body, validationResult } = require('express-validator');
const os = require('os');
const app = express();

// Environment variables
const PORT = process.env.PORT || 3000;
const HOST = process.env.HOST || '0.0.0.0';

// Serve static files
app.use(express.static(path.join(__dirname, 'public')));
app.use(express.json());

// Create bookings directory if it doesn't exist
const bookingsDir = path.join(__dirname, 'bookings');
if (!fs.existsSync(bookingsDir)) {
    fs.mkdirSync(bookingsDir);
}

// Helper function to get payment amount based on service
function getPaymentAmount(service) {
    const prices = {
        'island-tour': 100000,
        'sunset-cruise': 150000,
        'dinner-show': 200000,
        'default': 100000
    };
    return prices[service] || prices['default'];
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
        .isIn(['island-tour', 'sunset-cruise', 'dinner-show'])
        .withMessage('Invalid service selected'),
    
    body('date')
        .trim()
        .notEmpty()
        .withMessage('Date is required')
        .custom((value) => {
            const date = new Date(value);
            const minDate = new Date();
            minDate.setDate(minDate.getDate() + 1); // Minimum 1 day from today
            return date >= minDate;
        })
        .withMessage('Date must be at least 1 day from today'),
    
    body('time')
        .trim()
        .notEmpty()
        .withMessage('Time is required')
        .matches(/^(0[0-9]|1[0-9]|2[0-3]):[0-5][0-9]$/)
        .withMessage('Invalid time format (HH:mm)'),
    
    body('guests')
        .trim()
        .notEmpty()
        .withMessage('Number of guests is required')
        .isInt({ min: 1, max: 10 })
        .withMessage('Number of guests must be between 1 and 10')
];

// Get network IP address
const networkInterfaces = os.networkInterfaces();
let networkIp = '127.0.0.1';

Object.keys(networkInterfaces).forEach(interfaceName => {
    networkInterfaces[interfaceName].forEach(interface => {
        if (interface.family === 'IPv4' && !interface.internal) {
            networkIp = interface.address;
        }
    });
});

// Booking endpoint with validation
app.post('/api/book', validateBooking, (req, res) => {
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
            date,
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
                    accountName: "Samwel Lupala",
                    accountNumber: "0151025678",
                    bankName: "EXIM",
                    branch: "MLANDEGE"
                }
            };

            // Save payment details
            const bookingData = JSON.stringify({
                ...booking,
                paymentDetails
            });
            fs.writeFileSync(bookingFilePath, bookingData);

            res.json({
                success: true,
                message: 'Booking request received successfully',
                bookingId,
                paymentDetails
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

// Test endpoint
app.get('/', (req, res) => {
    res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Start server

