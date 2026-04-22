
### Entity data structure for each kit home
mutable struct KitHome
    id::Int64
    arrival_time::Float64    # time when the kit home arrives for machining
    start_service_times::Array{Float64,1}  # array of times when the kit home starts process i (rocess 1 is machining, and process 2 is assembly)
    completion_times::Array{Float64,1} # array of times when the kit home finishes process i
end
# generate a newly arrived kit home (where machining time and assembly time are unknown)
KitHome(id::Int64, arrival_time::Float64) =
    KitHome(id, arrival_time, [-888.88, -777.77], [-999.99,-666.66])

### Events
abstract type Event end

struct Arrival <: Event # kit home arrives
    id::Int64         # a unique event id
    khid::Int64       # the id of the kit home related to this event
    time::Float64     # the time of the event
end

mutable struct Comp <: Event # a kit home finishes process i
    id::Int64         # a unique event id
    khid::Int64       # the id of the kit home related to this event
    time::Float64     # the time of the event
    server::Int64     # ID of the server that is finishing, 1 for machining and 2 for assembly
end

### parameter structure
struct Parameters
    n_servers::Int
    seed::Int
    maxT::Float64
    ia_time::Array{Float64,1}
    machine_time::Array{Float64,1}
    assembly_time::Array{Float64,1}
    factory_space::Int64        # waiting space available for assembly
    time_units::String
end

### state structure
mutable struct FactoryState
    time::Float64                               # the system time (simulation time)
    n_entities::Int64                           # the number of entities to have been served
    n_events::Int64                             # tracks the number of events to have occured + queued
    event_queue::PriorityQueue{Event,Float64}   # to keep track of future arrivals/services
    kh_queues::Array{Queue{KitHome},1}         # the waiting queues (position 1 is the machining waiting queue, and position 2 is the assembly waiting queue)
    in_service::Array{Union{KitHome,Nothing},1}   # the kit home currently in service at process i if there is one
end

function FactoryInit(pars::Parameters) # create an initial state
    init_time = 0.0
    init_n_entities = 0
    init_n_events = 0
    init_event_queue = PriorityQueue{Event,Float64}()
    init_kh_queues = Array{Queue{KitHome},1}(undef, pars.n_servers)
    for i in 1:pars.n_servers
        init_kh_queues[i] = Queue{KitHome}()
    end
    init_in_service = Array{Union{KitHome,Nothing},1}(undef, pars.n_servers)
    for i in 1:pars.n_servers
        init_in_service[i] = nothing
    end
    return FactoryState(
        init_time,
        init_n_entities,
        init_n_events,
        init_event_queue,
        init_kh_queues,
        init_in_service,
    )
end

# setup random number generators
struct RandFns
    rng::StableRNGs.LehmerRNG
    interarrival_t::Function
    service_t::Array{Function,1}
end

# initialisation function for the simulation
function initialise(pars::Parameters)
    # construct random number generators
    rng = StableRNG(pars.seed)
    interarrival_t()=nothing
    if length(pars.ia_time)==1
        interarrival_t = () -> rand(rng,Exponential(pars.ia_time[1]))
    else
        interarrival_t = () ->rand(rng,Pareto(pars.ia_time[1],pars.ia_time[2]))
    end
    machine_t()=nothing
    if length(pars.machine_time)==1
        machine_t = () ->rand(rng,Exponential(pars.machine_time[1]))
    else
        machine_t = () ->rand(rng,Normal(pars.machine_time[1],pars.machine_time[2]))
    end
    assembly_t()=nothing
    if length(pars.assembly_time)==1
        assembly_t = () ->rand(rng,Exponential(pars.assembly_time[1]))
    else
        assembly_t = () ->rand(rng,Normal(pars.assembly_time[1],pars.assembly_time[2]))
    end

    Rfns = RandFns(rng,interarrival_t,[machine_t,assembly_t])

    #Construct system state
    factory = FactoryInit(pars)

    # add an arrival at time 0.0
    t0 = 0.0
    enqueue!(factory.event_queue, Arrival(factory.n_events, factory.n_entities,t0), t0)

    return (factory, Rfns)
end


function move_to_server!(factory::FactoryState, Rfns::RandFns, server::Integer)
    # move the kit home from a queue into service
    factory.in_service[server] = dequeue!(factory.kh_queues[server])
    factory.in_service[server].start_service_times[server] = factory.time # start service 'now'
    
    completion_time = factory.time + Rfns.service_t[server]()
    
    #Check that negative service times are not generated
    if completion_time < factory.time
        println("***NEGATIVE SERVICE TIME***, service time = ",completion_time-factory.time)
        println("***TERMINATE SIMULATION***")
        exit()
    end

    # create a finish event for the current process
    factory.n_events += 1
    finish_event = Comp(factory.n_events, factory.in_service[server].id, completion_time, server)
    enqueue!(factory.event_queue, finish_event, completion_time)
    
    return nothing
end

### Update functions
function update!(factory::FactoryState, pars::Parameters, Rfns::RandFns, event::Arrival)
    # create an arriving kit home and add it to the 1st queue
    new_kh = KitHome(event.khid, event.time)
    enqueue!(factory.kh_queues[1], new_kh)

    # generate next arrival and add it to the event queue
    factory.n_entities += 1    # new entity will enter the factory
    factory.n_events += 1      # increment the event counter
    future_arrival = Arrival(factory.n_events, factory.n_entities, factory.time + Rfns.interarrival_t())
    
    #Check that negative interarrival times are not generated
    if future_arrival.time < factory.time
        println("***NEGATIVE INTERARRIVAL TIME***, interarrival time = ",future_arrival.time-factory.time)
        println("***TERMINATE SIMULATION***")
        exit()
    end
    enqueue!(factory.event_queue, future_arrival, future_arrival.time)

    # if space is available, the kit home goes to service
    if factory.in_service[1] == nothing
        move_to_server!(factory, Rfns, 1)
    end
    return nothing
end

function delay_event!(factory::FactoryState, event::Event)
    # defer an event until after the next event in the list
    next_event_time = peek(factory.event_queue)[2] #See what the next event is, without dequeuing it
    event.time = next_event_time + eps() # add eps() so that this event occurs just after the next event
    enqueue!(factory.event_queue, event, event.time)
    return nothing
end

function update!(factory::FactoryState, pars::Parameters, Rfns::RandFns, event::Comp)
    server = event.server
    if server < pars.n_servers &&
       length(factory.kh_queues[server + 1]) >= pars.factory_space
        # if the server finishes, but there are too many machined units in the next queue,
        # then defer the event until the queue has space, i.e, the next finish event
        # but finding the next event is easy, and next finish is hard, so we delay the current event by one step
        delay_event!(factory, event)
    else
        # otherwise treat this as normal finish of service
        departing_kh = deepcopy(factory.in_service[server])
        factory.in_service[server] = nothing

        if !isempty(factory.kh_queues[server]) # if a kit home is waiting, move them to service
            move_to_server!(factory, Rfns, server)
        end

        if server < pars.n_servers
            # move the machined unit to the next queue
            departing_kh.completion_times[server] = factory.time
            enqueue!(factory.kh_queues[server + 1], departing_kh)
            if factory.in_service[server + 1] === nothing
                move_to_server!(factory, Rfns, server + 1)
            end
        else
            # or return the entity when it is leaving the factory for good
            departing_kh.completion_times[server] = factory.time
            return departing_kh
        end
    end
    return nothing
end

function run!(
    factory::FactoryState,
    pars::Parameters,
    Rfns::RandFns,
    fref_factory::IO,
    fref_kh::IO,
)
    # main simulation loop
    while factory.time < pars.maxT
        # grab the next event from the event queue
        (event, time) = dequeue_pair!(factory.event_queue)
        factory.time = time  # advance factory time to the new arrival
        
        if pars.seed == 1 && factory.time <= 100.0
            t = now()
            println("factory time = ",factory.time,", event = ",event,", number of events = ",factory.n_events,", at ",Dates.format(t, "yyyy-mm-dd at HH:MM:SS") ) # debug information for first few events when seed = 1
        end

        # write out event and state data before event
        write_state(fref_factory, factory, event, "before")

        # update the system based on the next event, and spawn new events.
        # return arrived/departed customer.
        departure = update!(factory, pars, Rfns, event)

        # write out event and state data after event
        write_state(fref_factory, factory, event, "after")

        # write out entity data if it was a departure from the factory
        if departure !== nothing
            write_entity(fref_kh, departure)
        end
    end
    return factory
end
