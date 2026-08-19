const express = require("express");
const cors = require("cors");
const Razorpay = require ("razorpay")
require("dotenv").config();
const app = express();
// ============================================================
// RAZORPAY
// ============================================================

const razorpay = new Razorpay({
  key_id: process.env.RAZORPAY_KEY_ID,
  key_secret: process.env.RAZORPAY_KEY_SECRET,
});

// ============================================================
// MIDDLEWARE
// ============================================================

app.use(cors());
app.use(express.json());

// ============================================================
// HOME
// ============================================================

app.get("/", (req, res) => {
  res.json({
    success: true,
    message: "TripConnect backend is running",
  });
});

// ============================================================
// HELPER FUNCTIONS
// ============================================================

function normalize(value) {
  if (!value) return "";

  return value
    .toString()
    .trim()
    .toLowerCase()
    .replace(/\s+/g, " ");
}

function isValidDate(dateString) {
  if (!dateString) return false;

  const date = new Date(dateString);

  return !Number.isNaN(date.getTime());
}

// ============================================================
// RAZORPAY PAYMENT API
// ============================================================

// ------------------------------------------------------------
// CREATE RAZORPAY ORDER
// ------------------------------------------------------------
app.post("/api/payment/create-order", async (req, res) => {
  try {
    const { amount } = req.body;

    // Amount received from Flutter is in RUPEES.
    // Example: ₹100 = 100 rupees.
    if (amount === undefined || amount === null || Number(amount) <= 0) {
      return res.status(400).json({
        success: false,
        message: "A valid payment amount is required.",
      });
    }

    // Convert rupees to paise.
    // Example: ₹100 → 10000 paise.
    const amountInPaise = Math.round(Number(amount) * 100);

    const options = {
      amount: amountInPaise,
      currency: "INR",
      receipt: `tripconnect_${Date.now()}`,
    };

    // Create Razorpay order
    const order = await razorpay.orders.create(options);

    console.log("");
    console.log("==============================================");
    console.log("RAZORPAY ORDER CREATED");
    console.log("Order ID:", order.id);
    console.log("Amount:", order.amount);
    console.log("Currency:", order.currency);
    console.log("==============================================");

    return res.status(201).json({
      success: true,
      orderId: order.id,
      amount: order.amount,
      currency: order.currency,
      keyId: process.env.RAZORPAY_KEY_ID,
    });

  } catch (error) {
    console.error("");
    console.error("==============================================");
    console.error("RAZORPAY ORDER CREATION ERROR");
    console.error("Message:", error.message);
    console.error("Description:", error.description);
    console.error("Status Code:", error.statusCode);
    console.error("Full Error:", error);
    console.error("==============================================");

    return res.status(500).json({
      success: false,
      message: "Failed to create Razorpay order.",
      error: error.message || "Unknown Razorpay error",
      description: error.description || null,
    });
  }
});

// ============================================================
// TRIP API
// ============================================================

// Temporary in-memory storage
// We will replace this with a real database later.
const trips = [];

// ------------------------------------------------------------
// CREATE TRIP
// ------------------------------------------------------------

app.post("/api/trips", (req, res) => {
  try {
    const {
      fromCity,
      destination,
      departureDate,
      returnDate,
      adults,
      children,
      infants,
      tripType,
      transportPreference,
      stayPreference,
      interests,
    } = req.body;

    console.log("");
    console.log("==============================================");
    console.log("CREATE TRIP REQUEST");
    console.log("==============================================");
    console.log("From:", fromCity);
    console.log("Destination:", destination);
    console.log("Departure:", departureDate);
    console.log("Return:", returnDate);
    console.log("Adults:", adults);
    console.log("Children:", children);
    console.log("Infants:", infants);
    console.log("Trip Type:", tripType);
    console.log("Transport:", transportPreference);
    console.log("Stay:", stayPreference);
    console.log("Interests:", interests);
    console.log("==============================================");

    // ----------------------------------------------------------
    // VALIDATION
    // ----------------------------------------------------------

    if (!fromCity || !destination) {
      return res.status(400).json({
        success: false,
        message: "fromCity and destination are required.",
      });
    }

    if (!departureDate || !isValidDate(departureDate)) {
      return res.status(400).json({
        success: false,
        message: "Valid departureDate is required.",
      });
    }

    if (!returnDate || !isValidDate(returnDate)) {
      return res.status(400).json({
        success: false,
        message: "Valid returnDate is required.",
      });
    }

    // ----------------------------------------------------------
    // CREATE TRIP ID
    // ----------------------------------------------------------

    const tripId =
      "trip_" +
      Date.now() +
      "_" +
      Math.random().toString(36).substring(2, 8);

    // ----------------------------------------------------------
    // CREATE TRIP OBJECT
    // ----------------------------------------------------------

    const trip = {
      id: tripId,

      fromCity: fromCity.toString().trim(),

      destination: destination.toString().trim(),

      departureDate: departureDate,

      returnDate: returnDate,

      adults: Number(adults) || 0,

      children: Number(children) || 0,

      infants: Number(infants) || 0,

      tripType: tripType || "Not Selected",

      transportPreference:
        transportPreference || "Not Selected",

      stayPreference:
        stayPreference || "Not Selected",

      interests: Array.isArray(interests)
        ? interests
        : [],

      // Food has intentionally been removed.
      // No food preference.
      // No food cost.

      transport: "Not Selected",

      hotel: "Not Selected",

      transportCost: 0,

      hotelCost: 0,

      activitiesCost: 0,

      autoBooking: false,

      createdAt: new Date().toISOString(),
    };

    // ----------------------------------------------------------
    // SAVE TRIP
    // ----------------------------------------------------------

    trips.push(trip);

    console.log("");
    console.log("TRIP CREATED SUCCESSFULLY");
    console.log("Trip ID:", trip.id);
    console.log("==============================================");

    // ----------------------------------------------------------
    // RESPONSE
    // ----------------------------------------------------------

    return res.status(201).json({
      success: true,
      message: "Trip created successfully.",
      trip: trip,
    });
  } catch (error) {
    console.error("Create trip error:", error);

    return res.status(500).json({
      success: false,
      message: "Failed to create trip.",
    });
  }
});

// ------------------------------------------------------------
// GET ALL TRIPS
// ------------------------------------------------------------

app.get("/api/trips", (req, res) => {
  return res.json({
    success: true,
    data: trips,
  });
});

// ------------------------------------------------------------
// GET SINGLE TRIP
// ------------------------------------------------------------

app.get("/api/trips/:tripId", (req, res) => {
  const trip = trips.find(
    (item) => item.id === req.params.tripId
  );

  if (!trip) {
    return res.status(404).json({
      success: false,
      message: "Trip not found.",
    });
  }

  return res.json({
    success: true,
    trip: trip,
  });
});

// ============================================================
// TRANSPORT API
// ============================================================

app.get("/api/transport", (req, res) => {
  const {
    fromCity,
    destination,
    departureDate,
    transportType,
  } = req.query;

  console.log("");
  console.log("==============================================");
  console.log("TRANSPORT REQUEST");
  console.log("==============================================");
  console.log("From:", fromCity);
  console.log("Destination:", destination);
  console.log("Departure Date:", departureDate);
  console.log("Transport Type:", transportType);
  console.log("==============================================");

  // ----------------------------------------------------------
  // VALIDATION
  // ----------------------------------------------------------

  if (!fromCity || !destination || !transportType) {
    return res.status(400).json({
      success: false,
      message:
        "fromCity, destination and transportType are required.",
    });
  }

  if (departureDate && !isValidDate(departureDate)) {
    return res.status(400).json({
      success: false,
      message: "Invalid departureDate.",
    });
  }

  // ----------------------------------------------------------
  // NORMALIZE INPUT
  // ----------------------------------------------------------

  const from = normalize(fromCity);
  const to = normalize(destination);
  const type = normalize(transportType);

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // ==========================================================

  const isHyderabadToAnanthagiri =
    (from === "hyderabad" || from === "hyderabad, telangana") &&
    (
      to === "ananthagiri hills" ||
      to === "ananthagiri" ||
      to === "ananthagiri hills, telangana"
    );

  // ----------------------------------------------------------
  // BUS
  // ----------------------------------------------------------

  if (isHyderabadToAnanthagiri && type === "bus") {
    return res.json([
      {
        id: "bus_hyd_vikarabad_001",
        provider: "TGSRTC",
        operatorName: "TGSRTC Express",
        transportType: "Bus",
        vehicleType: "Express",

        departure: "6:30 AM",
        arrival: "8:30 AM",
        duration: "2h 00m",

        price: 180,

        isGovernment: true,

        boardingPoints: [
          {
            id: "hyd_board_001",
            name: "MGBS Hyderabad",
            time: "6:00 AM",
          },
          {
            id: "hyd_board_002",
            name: "Mehdipatnam",
            time: "6:15 AM",
          },
          {
            id: "hyd_board_003",
            name: "Shamshabad",
            time: "6:45 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_001",
            name: "Vikarabad Bus Stand",
            time: "8:30 AM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },

      {
        id: "bus_hyd_vikarabad_002",
        provider: "TGSRTC",
        operatorName: "TGSRTC Super Luxury",
        transportType: "Bus",
        vehicleType: "Super Luxury",

        departure: "8:00 AM",
        arrival: "10:00 AM",
        duration: "2h 00m",

        price: 220,

        isGovernment: true,

        boardingPoints: [
          {
            id: "hyd_board_004",
            name: "MGBS Hyderabad",
            time: "7:30 AM",
          },
          {
            id: "hyd_board_005",
            name: "Mehdipatnam",
            time: "7:45 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_002",
            name: "Vikarabad Bus Stand",
            time: "10:00 AM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },

      {
        id: "bus_hyd_vikarabad_003",
        provider: "Private Bus",
        operatorName: "Vikarabad Express",
        transportType: "Bus",
        vehicleType: "AC Seater",

        departure: "10:30 AM",
        arrival: "12:30 PM",
        duration: "2h 00m",

        price: 250,

        isGovernment: false,

        boardingPoints: [
          {
            id: "hyd_board_006",
            name: "Mehdipatnam",
            time: "10:00 AM",
          },
          {
            id: "hyd_board_007",
            name: "Tolichowki",
            time: "10:15 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_003",
            name: "Vikarabad Bus Stand",
            time: "12:30 PM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },
    ]);
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // TRAIN
  // ==========================================================

  if (isHyderabadToAnanthagiri && type === "train") {
    return res.json([
      {
        id: "train_hyd_vikarabad_001",

        provider: "Indian Railways",
        operatorName: "Hyderabad → Vikarabad",

        transportType: "Train",
        vehicleType: "General / Second Sitting",

        departure: "7:00 AM",
        arrival: "8:30 AM",
        duration: "1h 30m",

        price: 120,

        isGovernment: true,

        boardingPoints: [
          {
            id: "train_board_001",
            name: "Secunderabad",
            time: "7:00 AM",
          },
        ],

        droppingPoints: [
          {
            id: "train_drop_001",
            name: "Vikarabad Junction",
            time: "8:30 AM",
          },
        ],

        routeNote:
          "From Vikarabad Junction, local transport may be required to reach Ananthagiri Hills.",
      },
    ]);
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // FLIGHT
  // ==========================================================

  if (isHyderabadToAnanthagiri && type === "flight") {
    return res.json([]);
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // CAR / CAB
  // ==========================================================

  if (
    isHyderabadToAnanthagiri &&
    (type === "car/cab" || type === "cab" || type === "car")
  ) {
    return res.json([
      {
        id: "cab_hyd_ananthagiri_001",

        provider: "TripConnect",
        operatorName: "TripConnect Cab",

        transportType: "Car/Cab",
        vehicleType: "Sedan",

        departure: "Flexible",
        arrival: "Flexible",
        duration: "Approximately 2h 30m",

        price: 2500,

        isGovernment: false,

        boardingPoints: [],
        droppingPoints: [],

        routeNote:
          "Private cab from Hyderabad to Ananthagiri Hills.",
      },

      {
        id: "cab_hyd_ananthagiri_002",

        provider: "TripConnect",
        operatorName: "TripConnect SUV",

        transportType: "Car/Cab",
        vehicleType: "SUV",

        departure: "Flexible",
        arrival: "Flexible",
        duration: "Approximately 2h 30m",

        price: 3500,

        isGovernment: false,

        boardingPoints: [],
        droppingPoints: [],

        routeNote:
          "Private SUV from Hyderabad to Ananthagiri Hills.",
      },
    ]);
  }

  // ==========================================================
  // HYDERABAD → VIJAYAWADA
  // ==========================================================

  const isHyderabadToVijayawada =
    (from === "hyderabad" || from === "hyderabad, telangana") &&
    (
      to === "vijayawada" ||
      to === "vijayawada, andhra pradesh"
    );

  // ----------------------------------------------------------
  // BUS
  // ----------------------------------------------------------

  if (isHyderabadToVijayawada && type === "bus") {
    return res.json([
      {
        id: "apsrtc_hyd_vij_001",

        provider: "APSRTC",
        operatorName: "APSRTC Super Luxury",

        transportType: "Bus",
        vehicleType: "Super Luxury",

        departure: "8:00 AM",
        arrival: "1:00 PM",
        duration: "5h 00m",

        price: 450,

        isGovernment: true,

        boardingPoints: [
          {
            id: "apsrtc_board_001",
            name: "Hyderabad MGBS",
            time: "7:30 AM",
          },
          {
            id: "apsrtc_board_002",
            name: "LB Nagar",
            time: "7:45 AM",
          },
          {
            id: "apsrtc_board_003",
            name: "Hayathnagar",
            time: "8:00 AM",
          },
        ],

        droppingPoints: [
          {
            id: "apsrtc_drop_001",
            name: "Vijayawada Bus Station",
            time: "1:00 PM",
          },
          {
            id: "apsrtc_drop_002",
            name: "Benz Circle",
            time: "1:15 PM",
          },
        ],
      },

      {
        id: "tgsrtc_hyd_vij_001",

        provider: "TGSRTC",
        operatorName: "TGSRTC Express",

        transportType: "Bus",
        vehicleType: "Express",

        departure: "9:00 AM",
        arrival: "2:30 PM",
        duration: "5h 30m",

        price: 500,

        isGovernment: true,

        boardingPoints: [
          {
            id: "tgsrtc_board_001",
            name: "MGBS Hyderabad",
            time: "8:30 AM",
          },
          {
            id: "tgsrtc_board_002",
            name: "Kukatpally",
            time: "8:50 AM",
          },
        ],

        droppingPoints: [
          {
            id: "tgsrtc_drop_001",
            name: "Vijayawada Bus Station",
            time: "2:30 PM",
          },
          {
            id: "tgsrtc_drop_002",
            name: "Benz Circle",
            time: "2:45 PM",
          },
        ],
      },

      {
        id: "orange_hyd_vij_001",

        provider: "Orange Travels",
        operatorName: "Orange Travels",

        transportType: "Bus",
        vehicleType: "AC Sleeper",

        departure: "8:30 PM",
        arrival: "7:00 AM",
        duration: "10h 30m",

        price: 850,

        isGovernment: false,

        boardingPoints: [
          {
            id: "orange_board_001",
            name: "Kukatpally",
            time: "7:45 PM",
          },
          {
            id: "orange_board_002",
            name: "Lakdikapul",
            time: "8:15 PM",
          },
          {
            id: "orange_board_003",
            name: "MGBS Hyderabad",
            time: "8:30 PM",
          },
        ],

        droppingPoints: [
          {
            id: "orange_drop_001",
            name: "Vijayawada Bus Station",
            time: "7:00 AM",
          },
          {
            id: "orange_drop_002",
            name: "Benz Circle",
            time: "7:15 AM",
          },
        ],
      },

      {
        id: "vrl_hyd_vij_001",

        provider: "VRL Travels",
        operatorName: "VRL Travels",

        transportType: "Bus",
        vehicleType: "AC Seater",

        departure: "7:00 PM",
        arrival: "6:30 AM",
        duration: "11h 30m",

        price: 780,

        isGovernment: false,

        boardingPoints: [
          {
            id: "vrl_board_001",
            name: "Kukatpally",
            time: "6:15 PM",
          },
          {
            id: "vrl_board_002",
            name: "Lakdikapul",
            time: "6:45 PM",
          },
        ],

        droppingPoints: [
          {
            id: "vrl_drop_001",
            name: "Vijayawada Bus Station",
            time: "6:30 AM",
          },
          {
            id: "vrl_drop_002",
            name: "Benz Circle",
            time: "6:45 AM",
          },
        ],
      },
    ]);
  }

  // ==========================================================
  // UNSUPPORTED ROUTE
  // ==========================================================

  console.log(
    `No demo transport available for ${fromCity} → ${destination} (${transportType})`
  );

  return res.json([]);
});

// ============================================================
// 404 HANDLER
// ============================================================

app.use((req, res) => {
  res.status(404).json({
    success: false,
    message: "API endpoint not found.",
  });
});

// ============================================================
// ERROR HANDLER
// ============================================================

app.use((err, req, res, next) => {
  console.error("Backend error:", err);

  res.status(500).json({
    success: false,
    message: "Internal server error.",
  });
});

// ============================================================
// SERVER
// ============================================================

const PORT = 3000;

app.listen(PORT, () => {
  console.log("");
  console.log("==============================================");
  console.log("TripConnect backend is running");
  console.log(`http://localhost:${PORT}`);
  console.log("==============================================");
});