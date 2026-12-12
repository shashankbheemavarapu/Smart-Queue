import 'nearby_place.dart';

class RestaurantMenuItem {
  final String id;
  final String name;
  final String description;
  final double rating;
  final int prepTimeMinutes;
  final double price;
  final bool isVeg;
  final String imageUrl;

  RestaurantMenuItem({
    required this.id,
    required this.name,
    required this.description,
    required this.rating,
    required this.prepTimeMinutes,
    required this.price,
    required this.isVeg,
    required this.imageUrl,
  });
}

class RestaurantMock {
  final String id;
  final String name;
  final String cuisine;
  final String location;
  final double distanceKm;
  final double rating;
  final String imageUrl;
  final String
  status; // 'OPEN NOW', 'LIMITED SLOTS', 'FULLY BOOKED', 'RESERVATION RECOMMENDED'
  final String
  queueStatus; // 'Tables Available', 'Low Crowd', 'Moderate Crowd', 'Heavy Crowd', 'Reservation Recommended'
  final int waitTimeMinutes;
  final bool preOrderAvailable;

  // Timings
  final String openingTime;
  final String lunchTimings;
  final String dinnerTimings;

  // Table availability
  final String twoSeaterStatus;
  final String fourSeaterStatus;
  final String familyTableStatus;
  final String partyHallStatus;

  // Forecast (0.0 to 1.0)
  final double forecastLunch;
  final double forecastEvening;
  final double forecastDinner;
  final double forecastLateNight;

  // Facilities
  final List<String> facilities;

  // Menu Categories & Items
  final List<RestaurantMenuItem> starters;
  final List<RestaurantMenuItem> mainCourse;
  final List<RestaurantMenuItem> desserts;
  final List<RestaurantMenuItem> beverages;
  final bool isReferenceSchedule;

  RestaurantMock({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.location,
    required this.distanceKm,
    required this.rating,
    required this.imageUrl,
    required this.status,
    required this.queueStatus,
    required this.waitTimeMinutes,
    required this.preOrderAvailable,
    required this.openingTime,
    required this.lunchTimings,
    required this.dinnerTimings,
    required this.twoSeaterStatus,
    required this.fourSeaterStatus,
    required this.familyTableStatus,
    required this.partyHallStatus,
    required this.forecastLunch,
    required this.forecastEvening,
    required this.forecastDinner,
    required this.forecastLateNight,
    required this.facilities,
    required this.starters,
    required this.mainCourse,
    required this.desserts,
    required this.beverages,
    this.isReferenceSchedule = true,
  });

  factory RestaurantMock.fromNearbyPlace(NearbyPlace place) {
    final verifiedHours = place.hasVerifiedHours;
    return RestaurantMock(
      id: place.placeId,
      name: place.name,
      cuisine: place.openingHours != null
          ? 'OpenStreetMap • Hours: ${place.openingHours}'
          : 'OpenStreetMap Dining Venue',
      location: place.address,
      distanceKm: place.distanceInKm,
      rating: place.rating,
      imageUrl: place.imageUrl ?? '',
      status: !verifiedHours
          ? 'HOURS N/A'
          : (place.openNow ? 'OPEN NOW' : 'CLOSED'),
      queueStatus: 'Firestore Live Queue',
      waitTimeMinutes: place.avgWaitMinutes,
      preOrderAvailable: false,
      openingTime: place.openingHours ?? 'Not available',
      lunchTimings: 'Not available',
      dinnerTimings: 'Not available',
      twoSeaterStatus: 'Check on reservation',
      fourSeaterStatus: 'Check on reservation',
      familyTableStatus: 'Check on reservation',
      partyHallStatus: 'Check on reservation',
      forecastLunch: 0.0,
      forecastEvening: 0.0,
      forecastDinner: 0.0,
      forecastLateNight: 0.0,
      facilities: place.facilities,
      starters: const [],
      mainCourse: const [],
      desserts: const [],
      beverages: const [],
      isReferenceSchedule: false,
    );
  }

  List<RestaurantMenuItem> get chefSpecials {
    final List<RestaurantMenuItem> all = [
      ...starters,
      ...mainCourse,
      ...desserts,
    ];
    all.sort((a, b) => b.rating.compareTo(a.rating));
    return all.take(5).toList();
  }
}

final List<RestaurantMock> mockRestaurants = [
  RestaurantMock(
    id: 'r1',
    name: 'Barbeque Nation',
    cuisine: 'BBQ • Buffet • Family Dining',
    location: 'Velachery, Chennai',
    distanceKm: 3.4,
    rating: 4.6,
    imageUrl:
        'https://images.unsplash.com/photo-1544025162-d76694265947?q=80&w=400&auto=format&fit=crop',
    status: 'OPEN NOW',
    queueStatus: 'Moderate Crowd',
    waitTimeMinutes: 12,
    preOrderAvailable: true,
    openingTime: '11:00 AM',
    lunchTimings: '12:00 PM – 3:30 PM',
    dinnerTimings: '6:30 PM – 11:00 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: '10 min wait',
    familyTableStatus: '18 min wait',
    partyHallStatus: 'Reservation Only',
    forecastLunch: 0.6,
    forecastEvening: 0.4,
    forecastDinner: 0.9,
    forecastLateNight: 0.2,
    facilities: [
      'Parking',
      'Free WiFi',
      'AC Dining',
      'Party Hall',
      'UPI Accepted',
      'Buffet Available',
      'Family Friendly',
    ],
    starters: [
      RestaurantMenuItem(
        id: 'r1_s1',
        name: 'BBQ Chicken Platter',
        description: 'Assorted flame-grilled chicken wings and skewers',
        rating: 4.8,
        prepTimeMinutes: 15,
        price: 599.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1544025162-d76694265947?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r1_s2',
        name: 'Paneer BBQ Skewers',
        description: 'Cottage cheese cubes marinated with spices and grilled',
        rating: 4.6,
        prepTimeMinutes: 12,
        price: 349.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1567188040759-fb8a883dc6d8?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r1_m1',
        name: 'Cajun Spiced Potatoes',
        description: 'Crispy baby potatoes tossed in cajun mayonnaise',
        rating: 4.9,
        prepTimeMinutes: 10,
        price: 299.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1518013006314-4306c22add80?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r1_m2',
        name: 'Grilled Fish',
        description: 'Tender fish fillets grilled with lemon butter sauce',
        rating: 4.7,
        prepTimeMinutes: 15,
        price: 449.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1519708227418-c8fd9a32b7a2?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r1_d1',
        name: 'Chocolate Lava Cake',
        description: 'Warm chocolate cake with a molten chocolate core',
        rating: 4.8,
        prepTimeMinutes: 8,
        price: 199.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r1_b1',
        name: 'Virgin Mojito',
        description: 'Refreshing blend of lime, mint, and soda water',
        rating: 4.5,
        prepTimeMinutes: 5,
        price: 129.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r2',
    name: 'Copper Kitchen',
    cuisine: 'South Indian • Veg • Non-Veg',
    location: 'Anna Nagar, Chennai',
    distanceKm: 2.1,
    rating: 4.4,
    imageUrl:
        'https://images.unsplash.com/photo-1552566626-52f8b828add9?q=80&w=400&auto=format&fit=crop',
    status: 'OPEN NOW',
    queueStatus: 'Tables Available',
    waitTimeMinutes: 8,
    preOrderAvailable: true,
    openingTime: '11:00 AM',
    lunchTimings: '12:00 PM – 3:30 PM',
    dinnerTimings: '6:30 PM – 11:00 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: 'Available',
    familyTableStatus: '8 min wait',
    partyHallStatus: 'Available',
    forecastLunch: 0.5,
    forecastEvening: 0.3,
    forecastDinner: 0.8,
    forecastLateNight: 0.1,
    facilities: ['Parking', 'AC Dining', 'UPI Accepted', 'Family Friendly'],
    starters: [
      RestaurantMenuItem(
        id: 'r2_s1',
        name: 'Paneer Tikka',
        description: 'Spiced cottage cheese cooked in tandoor',
        rating: 4.5,
        prepTimeMinutes: 12,
        price: 249.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1567188040759-fb8a883dc6d8?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r2_s2',
        name: 'Chicken 65',
        description: 'Deep fried spicy chicken chunks with curry leaves',
        rating: 4.6,
        prepTimeMinutes: 10,
        price: 279.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1610057099443-fde8c4d50f91?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r2_m1',
        name: 'Chicken Biryani',
        description: 'Aromatic basmati rice with spicy chicken masala',
        rating: 4.7,
        prepTimeMinutes: 15,
        price: 299.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1563379091339-03b21ab4a4f8?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r2_m2',
        name: 'Mutton Sukka',
        description: 'Tender mutton pieces dry-fried with spices',
        rating: 4.8,
        prepTimeMinutes: 18,
        price: 389.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1601309587747-234cf78e1b6f?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r2_m3',
        name: 'Paneer Butter Masala',
        description: 'Rich creamy cottage cheese gravy',
        rating: 4.6,
        prepTimeMinutes: 12,
        price: 259.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1601050690597-df056fb4ce78?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r2_m4',
        name: 'Butter Naan',
        description: 'Fluffy tandoori flatbread with butter',
        rating: 4.5,
        prepTimeMinutes: 6,
        price: 49.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1533777857889-4be7c70b33f7?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r2_d1',
        name: 'Brownie Sundae',
        description:
            'Fudgy brownie with vanilla ice cream and hot chocolate fudge',
        rating: 4.8,
        prepTimeMinutes: 7,
        price: 179.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1606313564200-e75d5e30476c?q=80&w=200&auto=format&fit=crop',
      ),
      RestaurantMenuItem(
        id: 'r2_d2',
        name: 'Falooda',
        description: 'Traditional rose milk dessert with ice cream and jelly',
        rating: 4.7,
        prepTimeMinutes: 8,
        price: 129.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1572490122747-3968b75cc699?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r2_b1',
        name: 'Fresh Lime Soda',
        description: 'Sweet and salty fresh lime drink with soda',
        rating: 4.4,
        prepTimeMinutes: 4,
        price: 79.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r3',
    name: 'Palmshore',
    cuisine: 'Arabian • Seafood • Biryani',
    location: 'Egmore, Chennai',
    distanceKm: 4.5,
    rating: 4.3,
    imageUrl:
        'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?q=80&w=400&auto=format&fit=crop',
    status: 'RESERVATION RECOMMENDED',
    queueStatus: 'Moderate Crowd',
    waitTimeMinutes: 15,
    preOrderAvailable: true,
    openingTime: '11:30 AM',
    lunchTimings: '12:00 PM – 4:00 PM',
    dinnerTimings: '6:30 PM – 11:30 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: '12 min wait',
    familyTableStatus: '20 min wait',
    partyHallStatus: 'Reservation Only',
    forecastLunch: 0.7,
    forecastEvening: 0.5,
    forecastDinner: 0.9,
    forecastLateNight: 0.3,
    facilities: [
      'Parking',
      'AC Dining',
      'UPI Accepted',
      'Family Friendly',
      'Buffet Available',
    ],
    starters: [
      RestaurantMenuItem(
        id: 'r3_s1',
        name: 'Arabian Shawarma Plate',
        description: 'Deconstructed grilled chicken shawarma with garlic paste',
        rating: 4.6,
        prepTimeMinutes: 10,
        price: 279.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1561651823-34fed022540e?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r3_m1',
        name: 'Alfaham Chicken',
        description: 'Arabian-spiced charcoal grilled chicken',
        rating: 4.7,
        prepTimeMinutes: 16,
        price: 449.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1598515214211-89d3c73ae83b?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r3_d1',
        name: 'Kunafa Dessert',
        description: 'Warm cheese-filled shredded pastry with sweet syrup',
        rating: 4.8,
        prepTimeMinutes: 12,
        price: 189.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1587314168485-3236d6710814?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r3_b1',
        name: 'Mint Mojito',
        description: 'Refreshing mojito with crushed fresh mint leaves',
        rating: 4.5,
        prepTimeMinutes: 5,
        price: 119.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r4',
    name: 'Murugan Idli Shop',
    cuisine: 'South Indian Vegetarian Classics',
    location: 'T. Nagar, Chennai',
    distanceKm: 1.2,
    rating: 4.5,
    imageUrl:
        'https://images.unsplash.com/photo-1601050690597-df056fb4ce78?q=80&w=400&auto=format&fit=crop',
    status: 'OPEN NOW',
    queueStatus: 'Low Crowd',
    waitTimeMinutes: 5,
    preOrderAvailable: true,
    openingTime: '7:00 AM',
    lunchTimings: '11:00 AM – 4:00 PM',
    dinnerTimings: '6:00 PM – 11:00 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: 'Available',
    familyTableStatus: '5 min wait',
    partyHallStatus: 'N/A',
    forecastLunch: 0.8,
    forecastEvening: 0.4,
    forecastDinner: 0.7,
    forecastLateNight: 0.1,
    facilities: ['AC Dining', 'UPI Accepted', 'Family Friendly'],
    starters: [
      RestaurantMenuItem(
        id: 'r4_s1',
        name: 'Ghee Podi Idli',
        description: 'Soft fluffy idlis smeared with ghee and spicy gun powder',
        rating: 4.9,
        prepTimeMinutes: 5,
        price: 89.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1601050690597-df056fb4ce78?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r4_m1',
        name: 'Mini Tiffin',
        description: 'Idli, vada, mini masala dosa, and sweet pongal combo',
        rating: 4.8,
        prepTimeMinutes: 10,
        price: 149.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1589301760014-d929f3979dbc?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r4_d1',
        name: 'Jigarthanda',
        description: 'Traditional Madurai cooling sweet dessert milk drink',
        rating: 4.7,
        prepTimeMinutes: 5,
        price: 99.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1572490122747-3968b75cc699?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r4_b1',
        name: 'Filter Coffee',
        description: 'Strong traditional South Indian filter coffee in tumbler',
        rating: 4.9,
        prepTimeMinutes: 4,
        price: 39.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r5',
    name: 'Hamsa',
    cuisine: 'Fine Dining • Veg • Heritage',
    location: 'Adyar, Chennai',
    distanceKm: 5.6,
    rating: 4.7,
    imageUrl:
        'https://images.unsplash.com/photo-1514933651103-005eec06c04b?q=80&w=400&auto=format&fit=crop',
    status: 'RESERVATION RECOMMENDED',
    queueStatus: 'Heavy Crowd',
    waitTimeMinutes: 25,
    preOrderAvailable: true,
    openingTime: '12:00 PM',
    lunchTimings: '12:00 PM – 3:00 PM',
    dinnerTimings: '7:00 PM – 11:00 PM',
    twoSeaterStatus: '15 min wait',
    fourSeaterStatus: '25 min wait',
    familyTableStatus: '30 min wait',
    partyHallStatus: 'Reservation Only',
    forecastLunch: 0.8,
    forecastEvening: 0.2,
    forecastDinner: 0.95,
    forecastLateNight: 0.0,
    facilities: [
      'Parking',
      'AC Dining',
      'UPI Accepted',
      'Family Friendly',
      'Wheelchair Access',
    ],
    starters: [
      RestaurantMenuItem(
        id: 'r5_s1',
        name: 'Tandoori Broccoli',
        description: 'Broccoli florets spiced and roasted in clay oven',
        rating: 4.6,
        prepTimeMinutes: 12,
        price: 320.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1544025162-d76694265947?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r5_m1',
        name: 'Paneer Makhani',
        description: 'Rich butter-cooked cottage cheese cubes in light gravy',
        rating: 4.8,
        prepTimeMinutes: 15,
        price: 390.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1601050690597-df056fb4ce78?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r5_d1',
        name: 'Elaneer Payasam',
        description: 'Sweet payasam made of fresh tender coconut milk',
        rating: 4.9,
        prepTimeMinutes: 8,
        price: 210.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1572490122747-3968b75cc699?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r5_b1',
        name: 'Rose Lassi',
        description: 'Sweet yogurt lassi flavored with premium rose syrup',
        rating: 4.6,
        prepTimeMinutes: 6,
        price: 130.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1572490122747-3968b75cc699?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r6',
    name: 'The Marina',
    cuisine: 'Premium Sea Food • Seafood Market',
    location: 'Nungambakkam, Chennai',
    distanceKm: 4.9,
    rating: 4.6,
    imageUrl:
        'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?q=80&w=400&auto=format&fit=crop',
    status: 'OPEN NOW',
    queueStatus: 'Moderate Crowd',
    waitTimeMinutes: 10,
    preOrderAvailable: true,
    openingTime: '12:00 PM',
    lunchTimings: '12:00 PM – 3:30 PM',
    dinnerTimings: '7:00 PM – 11:30 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: 'Available',
    familyTableStatus: '10 min wait',
    partyHallStatus: 'Available',
    forecastLunch: 0.6,
    forecastEvening: 0.4,
    forecastDinner: 0.9,
    forecastLateNight: 0.2,
    facilities: [
      'Parking',
      'Free WiFi',
      'AC Dining',
      'UPI Accepted',
      'Family Friendly',
      'Wheelchair Access',
    ],
    starters: [
      RestaurantMenuItem(
        id: 'r6_s1',
        name: 'Golden Fried Prawns',
        description: 'Jumbo prawns batter-fried until crispy gold',
        rating: 4.8,
        prepTimeMinutes: 12,
        price: 499.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1565557623262-b51c2513a641?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r6_m1',
        name: 'Marina Fish Curry',
        description: 'Traditional tangy fish curry made in clay pot',
        rating: 4.7,
        prepTimeMinutes: 18,
        price: 460.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1519708227418-c8fd9a32b7a2?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r6_d1',
        name: 'Vanilla Bean Ice Cream',
        description: 'Premium rich vanilla ice cream with fresh berry compote',
        rating: 4.6,
        prepTimeMinutes: 5,
        price: 150.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1572490122747-3968b75cc699?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r6_b1',
        name: 'Sparkling Apple Mojito',
        description: 'Fresh apple juice blended with mint leaves and soda',
        rating: 4.5,
        prepTimeMinutes: 6,
        price: 140.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
  RestaurantMock(
    id: 'r7',
    name: 'Absolute Barbecues',
    cuisine: 'Wish Grill • BBQ Buffet • Family Dining',
    location: 'T. Nagar, Chennai',
    distanceKm: 2.8,
    rating: 4.5,
    imageUrl:
        'https://images.unsplash.com/photo-1414235077428-338989a2e8c0?q=80&w=400&auto=format&fit=crop',
    status: 'OPEN NOW',
    queueStatus: 'Moderate Crowd',
    waitTimeMinutes: 14,
    preOrderAvailable: true,
    openingTime: '11:30 AM',
    lunchTimings: '12:00 PM – 3:30 PM',
    dinnerTimings: '6:30 PM – 10:30 PM',
    twoSeaterStatus: 'Available',
    fourSeaterStatus: '10 min wait',
    familyTableStatus: '15 min wait',
    partyHallStatus: 'Reservation Only',
    forecastLunch: 0.65,
    forecastEvening: 0.35,
    forecastDinner: 0.85,
    forecastLateNight: 0.1,
    facilities: [
      'Parking',
      'AC Dining',
      'UPI Accepted',
      'Buffet Available',
      'Family Friendly',
    ],
    starters: [
      RestaurantMenuItem(
        id: 'r7_s1',
        name: 'Crispy Corn',
        description: 'Crunchy sweet corn kernels tossed with onions and spices',
        rating: 4.7,
        prepTimeMinutes: 8,
        price: 199.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1518013006314-4306c22add80?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    mainCourse: [
      RestaurantMenuItem(
        id: 'r7_m1',
        name: 'BBQ Mutton Skewers',
        description: 'Tender mutton seekh skewers cooked over direct flame',
        rating: 4.8,
        prepTimeMinutes: 15,
        price: 499.0,
        isVeg: false,
        imageUrl:
            'https://images.unsplash.com/photo-1544025162-d76694265947?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    desserts: [
      RestaurantMenuItem(
        id: 'r7_d1',
        name: 'Angoori Gulab Jamun',
        description: 'Mini hot gulab jamuns served with sweet rabri',
        rating: 4.9,
        prepTimeMinutes: 6,
        price: 149.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1587314168485-3236d6710814?q=80&w=200&auto=format&fit=crop',
      ),
    ],
    beverages: [
      RestaurantMenuItem(
        id: 'r7_b1',
        name: 'Watermelon Cooler',
        description: 'Fresh watermelon juice muddled with mint and ginger',
        rating: 4.6,
        prepTimeMinutes: 5,
        price: 109.0,
        isVeg: true,
        imageUrl:
            'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?q=80&w=200&auto=format&fit=crop',
      ),
    ],
  ),
];
